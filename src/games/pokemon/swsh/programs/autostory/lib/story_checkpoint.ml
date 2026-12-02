module Failure = Engine_run.Failure
module Screen_walk = Swsh_actions.Screen_walk

type game_steps = {
  walk : Screen_walk.game_steps;
  mash_until_overworld :
    b_after_a:bool -> (unit, Engine_run.Failure.cause) result;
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

let is_battle_interrupt (walk : Swsh_rules.walk) (cause : Failure.cause) =
  cause.code = "battle_on_screen"
  || cause.code = "menu_not_open"
  || (walk.endpoint = None && cause.code = "walk_early_end")
  || cause.code = "walk_wrong_end"
     && String.ends_with ~suffix:"fade_white" cause.detail

let rec walk_clearing_battles steps walk left =
  match Screen_walk.run steps.walk walk with
  | Ok () -> Ok ()
  | Error cause when left > 0 && is_battle_interrupt walk cause ->
      steps.log "SwSh walk: battle interrupted; clearing and resuming.";
      let* () = steps.mash_until_overworld ~b_after_a:false in
      walk_clearing_battles steps walk (left - 1)
  | Error cause -> Error cause

let max_cleared_battles = 8

let run_own steps _ : Swsh_rules.Action.t -> _ = function
  | Walk walk -> Screen_walk.run steps.walk walk
  | Walk_clearing_battles walk ->
      walk_clearing_battles steps walk max_cleared_battles
  | Mash_until_overworld { b_after_a } -> steps.mash_until_overworld ~b_after_a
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
