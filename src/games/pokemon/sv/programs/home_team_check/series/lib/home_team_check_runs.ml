module Game = Sv_home_team_check.Home_team_check_game
module Series = Sv_series.Checkpoint_series

let ( let* ) = Result.bind
let load_title = Series.load_title
let sv_assets = "src/games/pokemon/sv/assets/"

let game_icon_path = function
  | Sv_actions.Game_choice.Scarlet -> sv_assets ^ "home-game-icon-scarlet.png"
  | Sv_actions.Game_choice.Violet -> sv_assets ^ "home-game-icon-violet.png"

let prepare options =
  let* cfg = Game.config_of_options options in
  let* team = Game.load_team () in
  let* templates =
    Pokemon_home.Home_templates.load ~game_icon_path:(game_icon_path cfg.game)
  in
  Ok (cfg, team, templates)

let check_program : _ Series.program =
  {
    name = "check-sv-team";
    expectation = Switch.Initial_screen.In_game_or_home;
    allow_save_end = false;
    prepare;
    check_plan = Game.check_plan;
    make_game =
      (fun ~log ~picture (cfg, team, templates) ->
        Game.make ~log ~picture ~templates ~team cfg);
  }

let run_series = Series.run_series check_program
