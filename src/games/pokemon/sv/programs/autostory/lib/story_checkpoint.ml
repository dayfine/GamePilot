let unsupported what =
  Error (Engine_run.Failure.cause ~repeats:true "unsupported" what)

let run ?on_event ~log ~backend ~l_stick_png checkpoint =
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
      game_actions = [];
      flag_holds = (fun _ -> false);
      position = (fun () -> None);
      between_rounds = (fun () -> unsupported "repeat");
      save = (fun () -> unsupported "opening has no save");
      reload = (fun () -> unsupported "opening has no save to reload");
    }
  in
  Sv_engine.Runner.run ?on_event game checkpoint
