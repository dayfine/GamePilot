module Failure = Engine_run.Failure
module Screen_walk = Swsh_actions.Screen_walk

type game_steps = {
  walk : Screen_walk.game_steps;
  mash_until_overworld :
    flee:bool ->
    b_after_a:bool ->
    timeout_ms:int option ->
    (unit, Engine_run.Failure.cause) result;
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
  align_camera : Camera_aim.landmark -> (unit, Engine_run.Failure.cause) result;
  herd_wooloo : Swsh_rules.herd -> (unit, Failure.cause) result;
  load_map : string -> (Pokemon_waypoint.Waypoint_map.t, string) result;
  game_actions : (string * Swsh_engine.Game.game_action) list;
  read_position : unit -> Swsh_engine.Pose.observed option;
  run_builtin : Swsh_engine.Plan.event -> (unit, Failure.cause) result;
  save : unit -> (unit, Failure.cause) result;
  log : string -> unit;
}

let unsupported action =
  Error (Failure.cause ~repeats:true "unsupported" action)

let ( let* ) = Result.bind
let sidestep_duration_ms = 600
let sidestep_angle_deg = 60.0
let full_circle_deg = 360.0
let max_stall_sidesteps = 2
let max_cleared_battles = 8

let normalize_deg deg =
  let wrapped = Float.rem deg full_circle_deg in
  if wrapped < 0.0 then wrapped +. full_circle_deg else wrapped

let sidestep_heading ~attempt ~slide_heading_deg current_deg =
  match (attempt, slide_heading_deg) with
  | 0, Some slide_deg -> normalize_deg slide_deg
  | 0, None -> normalize_deg (current_deg +. sidestep_angle_deg)
  | _ -> normalize_deg (current_deg -. sidestep_angle_deg)

let prepend_sidestep ~attempt ~slide_heading_deg (walk : Swsh_rules.walk) =
  match walk.legs with
  | [] -> None
  | head :: _ ->
      let angle_deg =
        sidestep_heading ~attempt ~slide_heading_deg head.angle_deg
      in
      let dodge : Engine_rules.Stick_leg.t =
        { angle_deg; walk_ms = sidestep_duration_ms }
      in
      Some (angle_deg, { walk with legs = dodge :: walk.legs })

(* A dialog the walk did not ask for (the Wild Area's "You found a note!",
   2026-12-06) is cleared like a battle; a battle still ends a walk whose
   endpoint is its white fade, since that walk is Done before this is asked. *)
let is_battle_interrupt (walk : Swsh_rules.walk) (cause : Failure.cause) =
  let wrong_end suffix =
    cause.code = "walk_wrong_end" && String.ends_with ~suffix cause.detail
  in
  cause.code = "battle_on_screen"
  || cause.code = "menu_not_open"
  || (walk.endpoint = None && cause.code = "walk_early_end")
  || wrong_end "fade_white"
  || (walk.endpoint <> Some Dialog && wrong_end "dialog")

let log_sidestep steps turn_deg =
  steps.log
    (Printf.sprintf
       "SwSh walk: stalled on obstacle; turning %.0f deg for %d ms and \
        resuming."
       turn_deg sidestep_duration_ms)

let endpoint_reached steps (remaining : Swsh_rules.walk) =
  match remaining.endpoint with
  | None -> false
  | Some expected -> (
      match (steps.walk.read_screen ()).observation with
      | Screen_walk.Endpoint actual -> actual = expected
      | Screen_walk.Overworld | Screen_walk.Battle | Screen_walk.Unknown ->
          false)

(* A door holds the player still a moment before its fade, which the motion
   check reads as a stall: 02.01's station door stalled on the threshold and the
   sidestep that followed walked on inside (2026-12-05). A walk that ends on an
   endpoint looks for it a little before checking control. *)
let endpoint_grace_polls = 5
let wall_settle_ms = 1500
let endpoint_poll_ms = 200

let endpoint_follows steps (remaining : Swsh_rules.walk) =
  let rec poll n =
    if endpoint_reached steps remaining then true
    else if n <= 0 then false
    else (
      steps.walk.submit (Wire.Wait { wait_ms = endpoint_poll_ms });
      poll (n - 1))
  in
  Option.is_some remaining.endpoint && poll endpoint_grace_polls

let rec run_walk steps ~clear_battles walk battles_left sidesteps_left =
  match Screen_walk.run_step steps.walk walk with
  | Screen_walk.Done -> Ok ()
  | Screen_walk.Interrupted { remaining; stalled = false; cause; _ }
    when clear_battles && battles_left > 0 && is_battle_interrupt walk cause ->
      steps.log "SwSh walk: battle interrupted; clearing and resuming.";
      let* () =
        steps.mash_until_overworld ~flee:true ~b_after_a:false ~timeout_ms:None
      in
      resume_after_clear steps ~clear_battles remaining (battles_left - 1)
  | Screen_walk.Interrupted
      { remaining; stalled = true; slide_heading_deg; cause } ->
      recover_stall steps ~clear_battles remaining ~slide_heading_deg ~cause
        battles_left sidesteps_left
  | Screen_walk.Interrupted { cause; _ } -> Error cause

(* A cleared battle leaves the player somewhere new, so the sidesteps spent
   before it no longer say anything about the obstacles ahead. *)
and resume_after_clear steps ~clear_battles remaining battles_left =
  if remaining.legs = [] then Ok ()
  else run_walk steps ~clear_battles remaining battles_left max_stall_sidesteps

and try_sidestep steps ~clear_battles (remaining : Swsh_rules.walk)
    ~slide_heading_deg ~cause battles_left sidesteps_left =
  let attempt = max_stall_sidesteps - sidesteps_left in
  match (remaining.legs, sidesteps_left <= 0) with
  | [], _ -> Ok ()
  | _, true -> Error cause
  | _, false -> (
      match prepend_sidestep ~attempt ~slide_heading_deg remaining with
      | None -> Ok ()
      | Some (turn_deg, dodged) ->
          log_sidestep steps turn_deg;
          run_walk steps ~clear_battles dodged battles_left (sidesteps_left - 1)
      )

and recover_stall steps ~clear_battles remaining ~slide_heading_deg ~cause
    battles_left sidesteps_left =
  if endpoint_follows steps remaining then (
    steps.log
      "SwSh walk: endpoint appeared right after the stall; stopping walk.";
    Ok ())
  else
    recover_stall_in_control steps ~clear_battles remaining ~slide_heading_deg
      ~cause battles_left sidesteps_left

and recover_stall_in_control steps ~clear_battles remaining ~slide_heading_deg
    ~cause battles_left sidesteps_left =
  match steps.walk.confirm_control () with
  | Error _ when (not clear_battles) && Option.is_some remaining.endpoint ->
      steps.log
        "SwSh walk: transition or cutscene took control; endpoint reached.";
      Ok ()
  | Error _ when clear_battles && endpoint_reached steps remaining ->
      steps.log "SwSh walk: endpoint appeared during stall; stopping walk.";
      Ok ()
  | Error _ when clear_battles && battles_left > 0 ->
      clear_and_resume steps ~clear_battles remaining battles_left
  | Error _ -> Error cause
  | Ok () when remaining.stop_on_wall ->
      confirm_wall steps ~clear_battles remaining battles_left
  | Ok () ->
      try_sidestep steps ~clear_battles remaining ~slide_heading_deg ~cause
        battles_left sidesteps_left

and clear_and_resume steps ~clear_battles remaining battles_left =
  steps.log "SwSh walk: cutscene or trainer interrupted; clearing and resuming.";
  let* () =
    steps.mash_until_overworld ~flee:true ~b_after_a:false ~timeout_ms:None
  in
  resume_after_clear steps ~clear_battles remaining (battles_left - 1)

(* A trainer who spots the player stops them a moment before the "!" and the
   battle take control, and a wild battle's flash follows its stall the same
   way, so control can still be free when a stall is checked. A walk that
   clears battles checks control once more after [wall_settle_ms] before
   calling a stall its wall. *)
and confirm_wall steps ~clear_battles remaining battles_left =
  let settled () =
    steps.walk.submit (Wire.Wait { wait_ms = wall_settle_ms });
    steps.walk.confirm_control ()
  in
  if clear_battles && battles_left > 0 && Result.is_error (settled ()) then
    clear_and_resume steps ~clear_battles remaining battles_left
  else (
    steps.log "SwSh walk: wall reached.";
    Ok ())

module Route_compiler = Pokemon_waypoint.Route_compiler
module Waypoint_map = Pokemon_waypoint.Waypoint_map

let route_failure code detail = Error (Failure.cause ~repeats:true code detail)

let map_stop : Swsh_rules.Route_stop.t -> Waypoint_map.stop_mode = function
  | Wall -> Wall
  | Dialog -> Dialog
  | Door -> Door
  | Trainer_pan -> Trainer_pan
  | Time -> Time

let with_last_stop last_stop legs =
  match (last_stop, List.rev legs) with
  | Some stop, (last : Route_compiler.leg) :: preceding ->
      List.rev ({ last with stop = map_stop stop } :: preceding)
  | _ -> legs

let compiled_legs (route : Swsh_rules.walk_route) map =
  match
    Route_compiler.compile map ~from_node:route.from_node ~to_node:route.to_node
  with
  | Error reason -> route_failure "route_compile" reason
  | Ok [] -> route_failure "route_empty" "walk_route needs two distinct nodes"
  | Ok legs when List.exists (fun (leg : Route_compiler.leg) -> leg.grass) legs
    ->
      route_failure "route_grass" "walk_route does not clear wild battles"
  | Ok legs -> Ok (with_last_stop route.last_stop legs)

let route_legs steps (route : Swsh_rules.walk_route) =
  match steps.load_map route.map with
  | Error reason -> route_failure "route_map" reason
  | Ok map -> compiled_legs route map

let leg_line map (leg : Route_compiler.leg) =
  Printf.sprintf "SwSh route %s: %s -> %s, %.0f deg, %d ms, until %s" map
    leg.from_node leg.to_node leg.heading_deg leg.duration_ms
    (Waypoint_map.stop_mode_to_string leg.stop)

let walk_route steps (route : Swsh_rules.walk_route) =
  let* legs = route_legs steps route in
  List.iter (fun leg -> steps.log (leg_line route.map leg)) legs;
  Screen_walk.run_waypoint_legs ~style:route.route_style steps.walk legs

(* The camera keeps swinging a moment after the stick is let go. *)
let turn_camera steps ~x ~hold_ms =
  Result.map steps.walk.submit (Camera_turn.press ~x ~hold_ms)

let run_own steps _ : Swsh_rules.Action.t -> _ = function
  | Walk walk -> run_walk steps ~clear_battles:false walk 0 max_stall_sidesteps
  | Walk_clearing_battles walk ->
      run_walk steps ~clear_battles:true walk max_cleared_battles
        max_stall_sidesteps
  | Walk_route route -> walk_route steps route
  | Mash_until_overworld { b_after_a; timeout_ms } ->
      steps.mash_until_overworld ~flee:false ~b_after_a ~timeout_ms
  | Open_menu -> steps.open_menu ()
  | Turn_camera { x; hold_ms } -> turn_camera steps ~x ~hold_ms
  | Align_camera { landmark } -> steps.align_camera landmark
  | Herd_wooloo herd -> steps.herd_wooloo herd

let checkpoint_game_steps steps : Swsh_engine.Game.t =
  {
    run_own = run_own steps;
    log = steps.log;
    run_builtin = steps.run_builtin;
    game_actions = steps.game_actions;
    flag_holds = (fun _ -> false);
    position = steps.read_position;
    between_rounds = (fun () -> unsupported "repeat");
    save = steps.save;
    reload = (fun () -> unsupported "repeat reload");
  }

type failure = Preflight of string | Checkpoint of Swsh_engine.Failure.t

let failure_to_string = function
  | Preflight reason -> reason
  | Checkpoint failure ->
      failure.event_id ^ ": "
      ^ Swsh_engine.Failure.reason_to_string failure.reason

let check_pose steps pose =
  match steps.read_position () with
  | Some observed when Swsh_engine.Pose.matches pose observed -> Ok ()
  | _ ->
      Error
        (Preflight
           ("SwSh start pose did not match " ^ Swsh_engine.Pose.to_string pose))

let check_start steps (plan : Swsh_engine.Plan.t) =
  if plan.game <> "swsh" then
    Error (Preflight ("expected a SwSh checkpoint, got " ^ plan.game))
  else if Option.is_some plan.repeat then
    Error (Preflight "SwSh checkpoint cannot repeat yet")
  else Option.fold ~none:(Ok ()) ~some:(check_pose steps) plan.checkpoint.start

let ( let* ) = Result.bind

let run ?on_event ?save_end steps (plan : Swsh_engine.Plan.t) =
  let* () = check_start steps plan in
  let end_at = Option.bind plan.postconditions Swsh_rules.position in
  Swsh_engine.Runner.run ?on_event ?save_end ?end_at
    (checkpoint_game_steps steps)
    plan.checkpoint
  |> Result.map_error (fun failure -> Checkpoint failure)
