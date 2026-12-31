module M = Multi_console
module Barrier = M.Barrier

type role = Left | Right

type game_steps = {
  enter_desk : unit -> (unit, string) result;
  seat_at_table : unit -> (unit, string) result;
  select_party_slot : int -> (unit, string) result;
  confirm_trade : unit -> (unit, string) result;
  wait_trade_and_evolution : allow_evolution:bool -> (bool, string) result;
  exit_trade_table : unit -> (unit, string) result;
  leave_trade_center : unit -> (unit, string) result;
  renew_lease : unit -> unit;
}

type timeouts = {
  desk_s : float;
  offer_s : float;
  trade_s : float;
  exit_s : float;
}

type summary = {
  trades_completed : int;
  left_evolutions : int;
  right_evolutions : int;
}

type named_barrier = { phase : string; barrier : Barrier.t }

type barriers = {
  desk_ready : named_barrier;
  seated : named_barrier;
  offer_selected : named_barrier;
  trade_confirmed : named_barrier;
  trade_done : named_barrier;
  done_exit : named_barrier;
}

let ( let* ) = Result.bind
let left_slot = "left"
let right_slot = "right"
let roles = [ left_slot; right_slot ]

(* Each barrier timeout exceeds its local step's poll timeout in {!Link_input}
   so a slow console reports its local failure before the sibling's barrier
   times out. *)
let desk_timeout_s = 180.0
let offer_timeout_s = 90.0
let trade_timeout_s = 180.0
let exit_timeout_s = 180.0

let default_timeouts =
  {
    desk_s = desk_timeout_s;
    offer_s = offer_timeout_s;
    trade_s = trade_timeout_s;
    exit_s = exit_timeout_s;
  }

let make_barriers ?log ?lease_interval_s () =
  let mk phase =
    Result.map
      (fun barrier -> { phase; barrier })
      (Barrier.create ?log ~phase ?lease_interval_s ~slots:roles ())
  in
  let* desk_ready = mk "desk_ready" in
  let* seated = mk "seated" in
  let* offer_selected = mk "offer_selected" in
  let* trade_confirmed = mk "trade_confirmed" in
  let* trade_done = mk "trade_done" in
  let* done_exit = mk "done" in
  Ok
    {
      desk_ready;
      seated;
      offer_selected;
      trade_confirmed;
      trade_done;
      done_exit;
    }

let arrive ~scope ~slot ~steps ~timeout_s { phase; barrier } =
  Barrier.arrive ~scope ~renew_lease:steps.renew_lease ~slot ~timeout_s barrier
  |> Result.map_error (fun err ->
         Printf.sprintf "%s: %s" phase (Barrier.describe_error err))

let slot_for_role role (pair : Trade_plan.pair) =
  match role with Left -> pair.left_slot | Right -> pair.right_slot

let run_one_trade ~scope ~slot ~role ~steps ~timeouts ~barriers ~allow_evolution
    pair =
  let party_slot = slot_for_role role pair in
  let* () = steps.select_party_slot party_slot in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.offer_s
      barriers.offer_selected
  in
  let* () = steps.confirm_trade () in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.offer_s
      barriers.trade_confirmed
  in
  let* evolved = steps.wait_trade_and_evolution ~allow_evolution in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.trade_s barriers.trade_done
  in
  Ok evolved

let rec run_trades ~scope ~slot ~role ~steps ~timeouts ~barriers
    ~allow_evolution ~evolutions = function
  | [] -> Ok evolutions
  | pair :: rest ->
      let* evolved =
        run_one_trade ~scope ~slot ~role ~steps ~timeouts ~barriers
          ~allow_evolution pair
      in
      let next_evos = if evolved then evolutions + 1 else evolutions in
      run_trades ~scope ~slot ~role ~steps ~timeouts ~barriers ~allow_evolution
        ~evolutions:next_evos rest

let run_slot_worker ~timeouts ~barriers ~steps_for_slot ~(plan : Trade_plan.t)
    ~scope ~slot =
  let role = if slot = left_slot then Left else Right in
  let steps = steps_for_slot slot in
  let* () = steps.enter_desk () in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.desk_s barriers.desk_ready
  in
  let* () = steps.seat_at_table () in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.desk_s barriers.seated
  in
  let* evolutions =
    run_trades ~scope ~slot ~role ~steps ~timeouts ~barriers
      ~allow_evolution:plan.allow_evolution ~evolutions:0 plan.steps
  in
  let* () = steps.exit_trade_table () in
  let* () =
    arrive ~scope ~slot ~steps ~timeout_s:timeouts.exit_s barriers.done_exit
  in
  let* () = steps.leave_trade_center () in
  Ok evolutions

let lookup_evolutions outcomes slot =
  match List.assoc_opt slot outcomes with Some n -> n | None -> 0

let run_with_runner ?log ?(timeouts = default_timeouts) ?lease_interval_s
    ~run_parallel ~steps_for_slot (plan : Trade_plan.t) =
  if plan.steps = [] then Error "trade plan has no steps"
  else
    let* barriers = make_barriers ?log ?lease_interval_s () in
    let results =
      run_parallel (run_slot_worker ~timeouts ~barriers ~steps_for_slot ~plan)
    in
    let* outcomes = M.all_ok results in
    Ok
      {
        trades_completed = List.length plan.steps;
        left_evolutions = lookup_evolutions outcomes left_slot;
        right_evolutions = lookup_evolutions outcomes right_slot;
      }

let run ?parent ?log ?(timeouts = default_timeouts) ?lease_interval_s ~left
    ~right (plan : Trade_plan.t) =
  run_with_runner ?log ~timeouts ?lease_interval_s
    ~run_parallel:(M.run_parallel ?parent ?log ~policy:M.Fail_fast ~slots:roles)
    ~steps_for_slot:(fun slot -> if slot = left_slot then left else right)
    plan
