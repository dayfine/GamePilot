module Failure = Engine_run.Failure
module Screen_walk = Swsh_actions.Screen_walk

type game_steps = {
  walk : Screen_walk.game_steps;
  read_position : unit -> Swsh_engine.Pose.observed option;
  run_builtin : Swsh_engine.Plan.event -> (unit, Failure.cause) result;
  log : string -> unit;
}

let unsupported action =
  Error (Failure.cause ~repeats:true "unsupported" action)

let checkpoint_game_steps steps : Swsh_engine.Game.t =
  {
    run_own =
      (fun _ (Swsh_rules.Action.Walk walk) -> Screen_walk.run steps.walk walk);
    log = steps.log;
    run_builtin = steps.run_builtin;
    game_actions = [];
    flag_holds = (fun _ -> false);
    position = steps.read_position;
    between_rounds = (fun () -> unsupported "repeat");
    save = (fun () -> unsupported "repeat save");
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

let run steps (plan : Swsh_engine.Plan.t) =
  let* () = check_start steps plan in
  let end_at = Option.bind plan.postconditions Swsh_rules.position in
  Swsh_engine.Runner.run ?end_at (checkpoint_game_steps steps) plan.checkpoint
  |> Result.map_error (fun failure -> Checkpoint failure)
