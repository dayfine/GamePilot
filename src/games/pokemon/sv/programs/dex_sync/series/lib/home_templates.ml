let sv_assets = "src/games/pokemon/sv/assets/"

let game_icon_path = function
  | Sv_actions.Game_choice.Scarlet -> sv_assets ^ "home-game-icon-scarlet.png"
  | Sv_actions.Game_choice.Violet -> sv_assets ^ "home-game-icon-violet.png"

let load game =
  Pokemon_home.Home_templates.load ~game_icon_path:(game_icon_path game)
