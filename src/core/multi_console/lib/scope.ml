type 'a outcome = Completed of 'a | Cancelled
type wait_error = Wait_cancelled of string | Timeout

type t = {
  id : string;
  log : Coord_log.recorder option;
  mutex : Mutex.t;
  cancelled : string option Atomic.t;
  mutable next_listener_id : int;
  mutable listeners : (int * (string -> unit)) list;
  mutable detach_parent : (unit -> unit) option;
}

type 'a wait_step = Done of ('a, wait_error) result | Run_tick | Wait_again

let default_poll_s = 0.005
let min_poll_s = 0.002
let default_tick_s = 5.0
let next_scope_num = Atomic.make 0

let describe_wait_error = function
  | Wait_cancelled reason -> "cancelled: " ^ reason
  | Timeout -> "timed out"

let fresh_id () =
  let n = Atomic.fetch_and_add next_scope_num 1 in
  Printf.sprintf "scope-%d" n

let is_cancelled t = Option.is_some (Atomic.get t.cancelled)
let cancel_reason t = Atomic.get t.cancelled
let stop_requested t () = is_cancelled t

let unsubscribe t listener_id =
  Mutex.protect t.mutex (fun () ->
      t.listeners <- List.filter (fun (id, _) -> id <> listener_id) t.listeners)

let subscribe_locked t cb () =
  match Atomic.get t.cancelled with
  | Some reason -> `Already reason
  | None ->
      let id = t.next_listener_id in
      t.next_listener_id <- id + 1;
      t.listeners <- (id, cb) :: t.listeners;
      `Registered id

let subscribe t cb =
  match Mutex.protect t.mutex (subscribe_locked t cb) with
  | `Already reason ->
      cb reason;
      Fun.id
  | `Registered id -> fun () -> unsubscribe t id

let cancel_locked t ~reason () =
  match Atomic.get t.cancelled with
  | Some _ -> None
  | None ->
      Atomic.set t.cancelled (Some reason);
      let cbs = List.map snd (List.rev t.listeners) in
      t.listeners <- [];
      Some cbs

let record_cancel ?target_slot ?at_seq t ~reason =
  Option.iter
    (fun log ->
      Coord_log.record log
        (Coord_log.Scope_cancel { scope_id = t.id; target_slot; at_seq; reason }))
    t.log

let cancel ?target_slot ?at_seq t ~reason =
  match Mutex.protect t.mutex (cancel_locked t ~reason) with
  | None -> ()
  | Some cbs ->
      record_cancel ?target_slot ?at_seq t ~reason;
      List.iter (fun cb -> cb reason) cbs

let detach t =
  let unsub =
    Mutex.protect t.mutex (fun () ->
        let fn = t.detach_parent in
        t.detach_parent <- None;
        fn)
  in
  Option.iter (fun fn -> fn ()) unsub

let create ?parent ?log ?id () =
  let id = Option.value id ~default:(fresh_id ()) in
  let t =
    {
      id;
      log;
      mutex = Mutex.create ();
      cancelled = Atomic.make None;
      next_listener_id = 0;
      listeners = [];
      detach_parent = None;
    }
  in
  (match parent with
  | None -> ()
  | Some p ->
      let unsub = subscribe p (fun reason -> cancel t ~reason) in
      Mutex.protect t.mutex (fun () -> t.detach_parent <- Some unsub));
  t

let run_uncancelled t body =
  let result = body () in
  if is_cancelled t then Cancelled else Completed result

let with_cancel t body =
  if is_cancelled t then Cancelled else run_uncancelled t body

let with_child ?log ?id parent body =
  let child = create ~parent ?log ?id () in
  Fun.protect
    ~finally:(fun () -> detach child)
    (fun () -> with_cancel child (fun () -> body child))

let check_deadline ~mutex ~cond ~deadline ~next_tick ~has_tick =
  let now = Unix.gettimeofday () in
  if now >= deadline then Done (Error Timeout)
  else if has_tick && now >= !next_tick then Run_tick
  else (
    Condition.wait cond mutex;
    Wait_again)

let step_locked ~scope ~mutex ~cond ~deadline ~next_tick ~has_tick ~check () =
  match check () with
  | Some v -> Done (Ok v)
  | None -> (
      match cancel_reason scope with
      | Some reason -> Done (Error (Wait_cancelled reason))
      | None -> check_deadline ~mutex ~cond ~deadline ~next_tick ~has_tick)

let step_under_lock ~scope ~mutex ~cond ~deadline ~next_tick ~has_tick ~check =
  Mutex.protect mutex
    (step_locked ~scope ~mutex ~cond ~deadline ~next_tick ~has_tick ~check)

let start_ticker ~mutex ~cond ~poll_s finished =
  Thread.create
    (fun () ->
      while not (Atomic.get finished) do
        Thread.delay poll_s;
        if not (Atomic.get finished) then
          Mutex.protect mutex (fun () -> Condition.broadcast cond)
      done)
    ()

let wait_blocking ~scope ~mutex ~cond ~timeout_s ~on_tick ~tick_s ~check =
  let start = Unix.gettimeofday () in
  let deadline = start +. timeout_s in
  let next_tick = ref (start +. tick_s) in
  let has_tick = Option.is_some on_tick in
  let poll_s = max min_poll_s (min default_poll_s (min timeout_s tick_s)) in
  let unsub =
    subscribe scope (fun _ ->
        Mutex.protect mutex (fun () -> Condition.broadcast cond))
  in
  let finished = Atomic.make false in
  let ticker = start_ticker ~mutex ~cond ~poll_s finished in
  let rec loop () =
    match
      step_under_lock ~scope ~mutex ~cond ~deadline ~next_tick ~has_tick ~check
    with
    | Done r -> r
    | Run_tick ->
        Option.iter (fun fn -> fn ()) on_tick;
        next_tick := Unix.gettimeofday () +. tick_s;
        loop ()
    | Wait_again -> loop ()
  in
  Fun.protect
    ~finally:(fun () ->
      Atomic.set finished true;
      unsub ();
      Thread.join ticker)
    loop

let wait_if_active ~scope ~mutex ~cond ~timeout_s ~on_tick ~tick_s ~check =
  match cancel_reason scope with
  | Some reason -> Error (Wait_cancelled reason)
  | None ->
      if timeout_s <= 0. then Error Timeout
      else wait_blocking ~scope ~mutex ~cond ~timeout_s ~on_tick ~tick_s ~check

let wait_on_cond ~scope ~mutex ~cond ~timeout_s ?on_tick
    ?(tick_interval_s = default_tick_s) ~check () =
  match Mutex.protect mutex check with
  | Some v -> Ok v
  | None ->
      wait_if_active ~scope ~mutex ~cond ~timeout_s ~on_tick
        ~tick_s:tick_interval_s ~check
