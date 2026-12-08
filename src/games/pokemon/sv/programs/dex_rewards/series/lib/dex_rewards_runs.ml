module Game = Sv_dex_rewards.Dex_rewards_game
module Series = Sv_series.Checkpoint_series

let load_title = Series.load_title

let rewards_program : _ Series.program =
  {
    name = "dex-rewards";
    expectation = Switch.Initial_screen.In_game_read_only;
    allow_save_end = true;
    prepare = Game.config_of_options;
    check_plan = Game.check_plan;
    make_game = (fun ~log ~picture cfg -> Game.make ~log ~picture cfg);
  }

let run_series = Series.run_series rewards_program
