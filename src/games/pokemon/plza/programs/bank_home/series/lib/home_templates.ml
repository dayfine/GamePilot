let plza_icon = "src/games/pokemon/plza/assets/home-game-icon.png"
let ( let* ) = Result.bind

let load () : (Plza_bank_home.Bank_home_game.templates, string) result =
  let* home = Pokemon_home.Home_templates.load ~game_icon_path:plza_icon in
  let* plza_title =
    Repo_io.Repo_files.read_bytes Plza_readers.Switch_home_tile.title_template
  in
  Ok { Plza_bank_home.Bank_home_game.home; plza_title }
