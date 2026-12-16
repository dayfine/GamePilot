type error =
  | Cancelled of string
  | Timeout
  | Poisoned of string
  | Unknown_slot of string
  | Already_arrived of string

type state =
  | Open of { round : int; arrived : string list }
  | State_poisoned of string

type t = {
  phase : string;
  slots : string list;
  count : int;
  lease_interval_s : float;
  log : Coord_log.recorder option;
  mutex : Mutex.t;
  cond : Condition.t;
  mutable state : state;
}

type arrival = Released of int | Waiting of int | Failed of error

let default_lease_interval_s = 5.0
let default_phase = "barrier"

let describe_error = function
  | Cancelled reason -> "barrier cancelled: " ^ reason
  | Timeout -> "barrier timed out"
  | Poisoned reason -> "barrier poisoned: " ^ reason
  | Unknown_slot slot -> Printf.sprintf "unknown barrier slot %S" slot
  | Already_arrived slot ->
      Printf.sprintf "slot %S already arrived at barrier" slot

let has_duplicates xs =
  let rec go seen = function
    | [] -> false
    | x :: rest -> List.mem x seen || go (x :: seen) rest
  in
  go [] xs

let create ?log ?(phase = default_phase)
    ?(lease_interval_s = default_lease_interval_s) ~slots () =
  if slots = [] then Error "barrier requires at least one slot"
  else if has_duplicates slots then Error "barrier slots must be unique"
  else
    Ok
      {
        phase;
        slots;
        count = List.length slots;
        lease_interval_s;
        log;
        mutex = Mutex.create ();
        cond = Condition.create ();
        state = Open { round = 0; arrived = [] };
      }

let record_event t event =
  Option.iter (fun log -> Coord_log.record log event) t.log

let poison_locked t ~reason () =
  match t.state with
  | State_poisoned _ -> None
  | Open { round; _ } ->
      t.state <- State_poisoned reason;
      Condition.broadcast t.cond;
      Some round

let poison t ~reason =
  match Mutex.protect t.mutex (poison_locked t ~reason) with
  | None -> ()
  | Some round ->
      record_event t
        (Coord_log.Barrier_abort { phase = t.phase; round; reason })

let record_or_release t ~round ~arrived' =
  if List.length arrived' = t.count then (
    t.state <- Open { round = round + 1; arrived = [] };
    Condition.broadcast t.cond;
    Released round)
  else (
    t.state <- Open { round; arrived = arrived' };
    Waiting round)

let add_slot t ~round ~arrived ~slot =
  if List.mem slot arrived then Failed (Already_arrived slot)
  else record_or_release t ~round ~arrived':(slot :: arrived)

let register_arrival_locked t ~slot () =
  match t.state with
  | State_poisoned reason -> Failed (Poisoned reason)
  | Open { round; arrived } -> add_slot t ~round ~arrived ~slot

let register_arrival t ~slot =
  Mutex.protect t.mutex (register_arrival_locked t ~slot)

let wait_for_release t ~scope ~renew_lease ~slot ~timeout_s ~my_round =
  let check () =
    match t.state with
    | Open { round; _ } when round > my_round -> Some (Ok ())
    | State_poisoned reason -> Some (Error (Poisoned reason))
    | Open _ -> None
  in
  match
    Scope.wait_on_cond ~scope ~mutex:t.mutex ~cond:t.cond ~timeout_s
      ?on_tick:renew_lease ~tick_interval_s:t.lease_interval_s ~check ()
  with
  | Ok res -> res
  | Error (Scope.Wait_cancelled reason) ->
      poison t ~reason;
      Error (Cancelled reason)
  | Error Scope.Timeout ->
      let reason =
        Printf.sprintf "slot %s timed out at barrier %s" slot t.phase
      in
      poison t ~reason;
      Error Timeout

let arrive_active ~scope ~renew_lease ~slot ~timeout_s t =
  match register_arrival t ~slot with
  | Failed err -> Error err
  | Released round ->
      record_event t (Coord_log.Barrier_arrive { phase = t.phase; slot; round });
      record_event t
        (Coord_log.Barrier_release { phase = t.phase; round; slots = t.slots });
      Ok ()
  | Waiting my_round ->
      record_event t
        (Coord_log.Barrier_arrive { phase = t.phase; slot; round = my_round });
      wait_for_release t ~scope ~renew_lease ~slot ~timeout_s ~my_round

let arrive ~scope ?renew_lease ~slot ~timeout_s t =
  if not (List.mem slot t.slots) then Error (Unknown_slot slot)
  else
    match Scope.cancel_reason scope with
    | Some reason ->
        poison t ~reason;
        Error (Cancelled reason)
    | None -> arrive_active ~scope ~renew_lease ~slot ~timeout_s t
