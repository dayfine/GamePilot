let unsupported what =
  Error (Engine_run.Failure.cause ~repeats:true "unsupported" what)

let new_game_action ~options ~new_game _event args =
  match New_game_event.choices ~options args with
  | Error e -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" e)
  | Ok choices -> new_game choices

let run ?on_event ~log ~backend ~l_stick_png ~options ~new_game ~change_settings
    ~map_tutorial ~pick_starter ~nemona_battle checkpoint =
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
          ("change_settings", fun _event _args -> change_settings ());
          ("map_tutorial", fun _event _args -> map_tutorial ());
          ("pick_starter", fun _event _args -> pick_starter ());
          ("nemona_battle", fun _event _args -> nemona_battle ());
        ];
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      between_rounds = (fun () -> unsupported "repeat");
      save = (fun () -> unsupported "opening has no save");
      reload = (fun () -> unsupported "opening has no save to reload");
    }
  in
  Sv_engine.Runner.run ?on_event game checkpoint
