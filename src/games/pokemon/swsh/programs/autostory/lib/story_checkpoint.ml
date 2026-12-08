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
      let camera = if walk.camera = [] then [] else (0., 0.) :: walk.camera in
      Some (angle_deg, { walk with legs = dodge :: walk.legs; camera })

(* An unexpected dialog (such as a Wild Area item note) is cleared like a
   battle; a battle still ends a walk whose endpoint is its white fade, since
   that walk is Done before this is asked. A screen event before the last leg
   is a battle's opening fade or such a note, whatever the walk ends on. *)
let is_battle_interrupt (walk : Swsh_rules.walk) (cause : Failure.cause) =
  let wrong_end suffix =
    cause.code = "walk_wrong_end" && String.ends_with ~suffix cause.detail
  in
  cause.code = "battle_on_screen"
  || cause.code = "menu_not_open"
  || cause.code = "walk_early_end"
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
   check reads as a stall. A walk that ends on an endpoint looks for it a
   little before checking control. *)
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

(* A wild battle leaves the free camera behind the player, who faced the broken
   leg's way: turning back by its heading keeps later legs' directions. *)
let log_camera_back steps signed_deg =
  steps.log
    (Printf.sprintf
       "SwSh walk: camera behind the player again; turning it back %.0f deg."
       signed_deg)

let turn_camera_back steps (leg : Engine_rules.Stick_leg.t) =
  match Camera_turn.back_from_heading leg.angle_deg with
  | None -> Ok ()
  | Some { Camera_turn.signed_deg; x; hold_ms } ->
      let* press = Camera_turn.press ~x ~y:0. ~hold_ms in
      log_camera_back steps signed_deg;
      Ok (steps.walk.submit press)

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
  match remaining.legs with
  | [] -> Swsh_actions.Area_watch.out_of_legs remaining
  | broken :: _ ->
      let* () =
        match remaining.style with
        | Steer -> Ok ()
        | Free_camera -> turn_camera_back steps broken
      in
      run_walk steps ~clear_battles remaining battles_left max_stall_sidesteps

and try_sidestep steps ~clear_battles (remaining : Swsh_rules.walk)
    ~slide_heading_deg ~cause battles_left sidesteps_left =
  let attempt = max_stall_sidesteps - sidesteps_left in
  match (remaining.legs, sidesteps_left <= 0) with
  | [], _ -> Swsh_actions.Area_watch.out_of_legs remaining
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

(* The camera keeps swinging a moment after the stick is let go. *)
let turn_camera steps ~x ~y ~hold_ms =
  Result.map steps.walk.submit (Camera_turn.press ~x ~y ~hold_ms)

(* + gets on or off the Rotom Bike; the mount animation takes about a
   second before the stick steers the bike. *)
let bike_press_ms = 100
let bike_settle_ms = 1500

let toggle_bike steps =
  Ok
    (steps.walk.submit
       (Wire.press ~hold_ms:bike_press_ms ~cooldown_ms:bike_settle_ms
          [ Wire.Plus ]))

let plain_walk steps walk =
  run_walk steps ~clear_battles:false walk 0 max_stall_sidesteps

let run_own steps _ : Swsh_rules.Action.t -> _ = function
  | Walk walk -> plain_walk steps walk
  | Walk_clearing_battles walk ->
      run_walk steps ~clear_battles:true walk max_cleared_battles
        max_stall_sidesteps
  | Walk_route route ->
      Walk_route.run ~load_map:steps.load_map ~log:steps.log steps.walk route
  | Mash_until_overworld { b_after_a; timeout_ms } ->
      steps.mash_until_overworld ~flee:false ~b_after_a ~timeout_ms
  | Open_menu -> steps.open_menu ()
  | Turn_camera { x; y; hold_ms } -> turn_camera steps ~x ~y ~hold_ms
  | Toggle_bike -> toggle_bike steps
  | Align_camera { landmark } -> steps.align_camera landmark
  | Herd_wooloo herd -> steps.herd_wooloo herd

let mash_a steps timeout_ms =
  steps.mash_until_overworld ~flee:false ~b_after_a:false
    ~timeout_ms:(Some timeout_ms)

let gym_leader_battle steps =
  Gym_leader_battle.action
    { walk = plain_walk steps; mash_until_overworld = mash_a steps }

let checkpoint_game_steps steps : Swsh_engine.Game.t =
  {
    run_own = run_own steps;
    log = steps.log;
    run_builtin = steps.run_builtin;
    game_actions =
      (Gym_leader_battle.action_name, gym_leader_battle steps)
      :: steps.game_actions;
    flag_holds = (fun _ -> false);
    position = steps.read_position;
    pose_matches = None;
    move_to_start = None;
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

let run ?on_event ?save_end steps (plan : Swsh_engine.Plan.t) =
  let* () = check_start steps plan in
  let end_at = Option.bind plan.postconditions Swsh_rules.position in
  Swsh_engine.Runner.run ?on_event ?save_end ?end_at
    (checkpoint_game_steps steps)
    plan.checkpoint
  |> Result.map_error (fun failure -> Checkpoint failure)
