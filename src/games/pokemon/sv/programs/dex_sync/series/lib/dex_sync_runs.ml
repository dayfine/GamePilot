module Game = Sv_dex_sync.Dex_sync_game
module Series = Sv_series.Checkpoint_series

let ( let* ) = Result.bind
let load_title = Series.load_title

let prepare options =
  let* cfg = Game.config_of_options options in
  let* templates = Home_templates.load cfg.game in
  Ok (cfg, templates)

let sync_program : _ Series.program =
  {
    name = "dex-sync-sv";
    expectation = Switch.Initial_screen.In_game_or_home;
    allow_save_end = false;
    prepare;
    check_plan = Game.check_plan;
    make_game =
      (fun ~log ~picture (cfg, templates) ->
        Game.make ~log ~picture ~templates cfg);
  }

let run_series = Series.run_series sync_program
