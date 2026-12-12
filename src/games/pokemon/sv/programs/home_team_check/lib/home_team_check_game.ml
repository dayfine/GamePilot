module Failure = Engine_run.Failure
module Game = Sv_engine.Game
module Plan = Sv_engine.Plan
module Session = Pokemon_home.Team_check_session

let ( let* ) = Result.bind

type config = { game : Sv_actions.Game_choice.t; box : int }

let action = "check_team_in_home"
let box_key = "box"
let default_box = 91
let team_file = "src/games/pokemon/sv/programs/home_team_check/team.json"

let load_team () =
  let* json = Repo_io.Repo_files.read_json team_file in
  Result.map_error
    (fun e -> team_file ^ ": " ^ e)
    (Pokemon_home.Team_check.of_json json)

let config_of_options options =
  let* game = Sv_actions.Game_choice.of_options options in
  let box =
    Option.value ~default:default_box (Run_options.int options box_key)
  in
  Ok { game; box }

let session_config cfg : Session.config =
  {
    box = cfg.box;
    slots = Session.row_slots 1;
    template_boxes = Session.living_dex_boxes;
  }

let check_event (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action [], Some way when way = action -> Ok ()
  | Named_action _, Some way when way = action ->
      Error
        (event.id ^ ": " ^ action
       ^ " takes no args: configure it with --options")
  | _ -> Error (event.id ^ ": check-sv-team's plans name only " ^ action)

let check_plan (plan : Plan.t) =
  match plan.checkpoint.events with
  | [] -> Error (plan.checkpoint.checkpoint_id ^ ": no " ^ action ^ " event")
  | events ->
      List.fold_left
        (fun acc event -> Result.bind acc (fun () -> check_event event))
        (Ok ()) events

let bad_args (event : Plan.event) detail =
  Error (Failure.cause ~repeats:true "bad_args" (event.id ^ ": " ^ detail))

let judged team (verdict : Pokemon_home.Team_check.verdict) =
  if Pokemon_home.Team_check.holds verdict then Ok ()
  else
    Error
      (Failure.cause ~repeats:true "team_differs"
         (String.concat "; " (Pokemon_home.Team_check.report team verdict)))

let summary cfg team =
  let names =
    List.map (fun (m : Pokemon_home.Team_check.member) -> m.species) team
  in
  Printf.sprintf "Checking HOME box %d row 1 with Pokémon %s for: %s." cfg.box
    (Sv_actions.Game_choice.name cfg.game)
    (String.concat ", " names)

let run_check ~log ~picture ~templates ~team cfg =
  log (summary cfg team);
  let* verdict =
    Result.map_error
      (Failure.cause "home_team_check_failed")
      (Session.run ~log ~picture templates (session_config cfg) team)
  in
  judged team verdict

let check_action ~log ~picture ~templates ~team cfg (event : Plan.event) =
  function
  | [] -> run_check ~log ~picture ~templates ~team cfg
  | (key, _) :: _ -> bad_args event (key ^ " is not an arg of " ^ action)

let no_handler what () =
  Error
    (Failure.cause ~repeats:true "no_handler"
       ("check-sv-team runs " ^ action ^ " only, no " ^ what))

let make ~log ~picture ~templates ~team cfg : Game.t =
  {
    run_own = (fun _ _ -> no_handler "walk" ());
    run_builtin = (fun _ -> no_handler "talk, answer, scene or save" ());
    game_actions = [ (action, check_action ~log ~picture ~templates ~team cfg) ];
    flag_holds = (fun _ -> false);
    position = (fun () -> None);
    pose_matches = None;
    move_to_start = None;
    between_rounds = (fun () -> Ok ());
    save = no_handler "save (nothing is saved)";
    reload = no_handler "reload";
    log;
  }
