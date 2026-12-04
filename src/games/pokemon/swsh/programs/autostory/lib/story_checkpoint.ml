module Failure = Engine_run.Failure
module Screen_walk = Swsh_actions.Screen_walk

type game_steps = {
  walk : Screen_walk.game_steps;
  mash_until_overworld :
    flee:bool -> b_after_a:bool -> (unit, Engine_run.Failure.cause) result;
  open_menu : unit -> (unit, Engine_run.Failure.cause) result;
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

let is_battle_interrupt (walk : Swsh_rules.walk) (cause : Failure.cause) =
  cause.code = "battle_on_screen"
  || cause.code = "menu_not_open"
  || (walk.endpoint = None && cause.code = "walk_early_end")
  || cause.code = "walk_wrong_end"
     && String.ends_with ~suffix:"fade_white" cause.detail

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

let rec run_walk steps ~clear_battles walk battles_left sidesteps_left =
  match Screen_walk.run_step steps.walk walk with
  | Screen_walk.Done -> Ok ()
  | Screen_walk.Interrupted { remaining; stalled = false; cause; _ }
    when clear_battles && battles_left > 0 && is_battle_interrupt walk cause ->
      steps.log "SwSh walk: battle interrupted; clearing and resuming.";
      let* () = steps.mash_until_overworld ~flee:true ~b_after_a:false in
      resume_after_clear steps ~clear_battles remaining (battles_left - 1)
        sidesteps_left
  | Screen_walk.Interrupted
      { remaining; stalled = true; slide_heading_deg; cause } ->
      recover_stall steps ~clear_battles remaining ~slide_heading_deg ~cause
        battles_left sidesteps_left
  | Screen_walk.Interrupted { cause; _ } -> Error cause

and resume_after_clear steps ~clear_battles remaining battles_left
    sidesteps_left =
  if remaining.legs = [] then Ok ()
  else run_walk steps ~clear_battles remaining battles_left sidesteps_left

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
  match steps.walk.confirm_control () with
  | Error _ when (not clear_battles) && Option.is_some remaining.endpoint ->
      steps.log
        "SwSh walk: transition or cutscene took control; endpoint reached.";
      Ok ()
  | Error _ when clear_battles && endpoint_reached steps remaining ->
      steps.log "SwSh walk: endpoint appeared during stall; stopping walk.";
      Ok ()
  | Error _ when clear_battles && battles_left > 0 ->
      steps.log
        "SwSh walk: cutscene or trainer interrupted; clearing and resuming.";
      let* () = steps.mash_until_overworld ~flee:true ~b_after_a:false in
      resume_after_clear steps ~clear_battles remaining (battles_left - 1)
        sidesteps_left
  | Error _ -> Error cause
  | Ok () when remaining.stop_on_wall ->
      steps.log "SwSh walk: wall reached.";
      Ok ()
  | Ok () ->
      try_sidestep steps ~clear_battles remaining ~slide_heading_deg ~cause
        battles_left sidesteps_left

let run_own steps _ : Swsh_rules.Action.t -> _ = function
  | Walk walk -> run_walk steps ~clear_battles:false walk 0 max_stall_sidesteps
  | Walk_clearing_battles walk ->
      run_walk steps ~clear_battles:true walk max_cleared_battles
        max_stall_sidesteps
  | Mash_until_overworld { b_after_a } ->
      steps.mash_until_overworld ~flee:false ~b_after_a
  | Open_menu -> steps.open_menu ()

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
