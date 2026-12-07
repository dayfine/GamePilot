module Failure = Engine_run.Failure
module Game = Sv_engine.Game
module Plan = Sv_engine.Plan

let ( let* ) = Result.bind

type config = {
  game : Sv_actions.Game_choice.t;
  sync : Pokemon_home.Box_sync.config;
}

let action = "dex_sync_in_home"
let sv_game_boxes = 32

let config_of_options options =
  let* game = Sv_actions.Game_choice.of_options options in
  let* sync =
    Pokemon_home.Box_sync_options.of_options ~game_boxes:sv_game_boxes options
  in
  Ok { game; sync }

let check_event (event : Plan.event) =
  match (event.kind, event.way) with
  | Named_action [], Some way when way = action -> Ok ()
  | Named_action _, Some way when way = action ->
      Error
        (event.id ^ ": " ^ action
       ^ " takes no args: configure it with --options")
  | _ -> Error (event.id ^ ": dex-sync-sv's plans name only " ^ action)

let check_plan (plan : Plan.t) =
  match plan.checkpoint.events with
  | [] -> Error (plan.checkpoint.checkpoint_id ^ ": no " ^ action ^ " event")
  | events ->
      List.fold_left
        (fun acc event -> Result.bind acc (fun () -> check_event event))
        (Ok ()) events

let bad_args (event : Plan.event) detail =
  Error (Failure.cause ~repeats:true "bad_args" (event.id ^ ": " ^ detail))

let sync_summary cfg =
  Printf.sprintf "Syncing HOME %d..%d with Pokémon %s (boxes %d..%d)."
    cfg.sync.home_start
    (cfg.sync.home_start + cfg.sync.box_count - 1)
    (Sv_actions.Game_choice.name cfg.game)
    cfg.sync.game_boxes
    (cfg.sync.game_boxes - cfg.sync.box_count + 1)

let sync_action ~log ~picture ~templates cfg (event : Plan.event) = function
  | [] ->
      log (sync_summary cfg);
      Result.map_error
        (Failure.cause "home_dex_sync_failed")
        (Pokemon_home.Box_sync.run ~log ~picture templates cfg.sync)
  | (key, _) :: _ -> bad_args event (key ^ " is not an arg of " ^ action)

let no_handler what () =
  Error
    (Failure.cause ~repeats:true "no_handler"
       ("dex-sync-sv runs " ^ action ^ " only, no " ^ what))

let make ~log ~picture ~templates cfg : Game.t =
  {
    run_own = (fun _ _ -> no_handler "walk" ());
    run_builtin = (fun _ -> no_handler "talk, answer, scene or save" ());
    game_actions = [ (action, sync_action ~log ~picture ~templates cfg) ];
    flag_holds = (fun _ -> false);
    position = (fun () -> None);
    pose_matches = None;
    move_to_start = None;
    between_rounds = (fun () -> Ok ());
    save = no_handler ("save (Pokémon HOME saves inside " ^ action ^ ")");
    reload = no_handler "reload";
    log;
  }
