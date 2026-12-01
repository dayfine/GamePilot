let unsupported what =
  Error (Engine_run.Failure.cause ~repeats:true "unsupported" what)

let new_game_action ~options ~new_game _event args =
  match New_game_event.choices ~options args with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok choices -> new_game choices

let ignoring_args play _event _args = play ()

(* The game actions that play a {!Walk_and_talk} route, by name. *)
let route_actions walk_and_talk =
  List.map
    (fun (name, route) -> (name, ignoring_args (fun () -> walk_and_talk route)))
    [
      ("nemona_battle", Walk_and_talk.nemona_battle);
      ("mom_sandwich", Walk_and_talk.mom_sandwich);
      ("catch_tutorial", Walk_and_talk.catch_tutorial);
    ]

(* The end save: none after the new game, which ends in the opening movie,
   before the game can save. *)
let end_save ~log ~save (checkpoint : Sv_engine.Plan.checkpoint) () =
  if New_game_event.starts_from_home checkpoint then (
    log "[Run] the new game ends in the opening movie: nothing to save yet";
    Ok ())
  else save ()

let run ?on_event ?save_end ~log ~backend ~l_stick_png ~options ~new_game
    ~change_settings ~map_tutorial ~pick_starter ~walk_and_talk ~save checkpoint
    =
  let run_own _event Sv_rules.Action.Opening_movie =
    Result.map_error
      (Engine_run.Failure.cause ~repeats:true "opening_movie")
      (Opening_movie.run ~backend ~l_stick_png)
  in
  let game : Sv_engine.Game.t =
    {
      run_own;
      log;
      run_builtin = (fun event -> unsupported event.id);
      game_actions =
        [
          ("new_game", new_game_action ~options ~new_game);
          ("change_settings", ignoring_args change_settings);
          ("map_tutorial", ignoring_args map_tutorial);
          ("pick_starter", ignoring_args pick_starter);
        ]
        @ route_actions walk_and_talk;
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      between_rounds = (fun () -> unsupported "repeat");
      save = end_save ~log ~save checkpoint;
      reload = (fun () -> unsupported "no reload of the save yet");
    }
  in
  Sv_engine.Runner.run ?on_event ?save_end game checkpoint
