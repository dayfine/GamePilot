module Home_tile = Sv_readers.Home_tile
module Game_choice = Sv_actions.Game_choice

let tile_of : Game_choice.t -> Home_tile.game = function
  | Scarlet -> Scarlet
  | Violet -> Violet

let games = Game_choice.[ Scarlet; Violet ]

let read_art g =
  Result.map
    (fun png -> (g, png))
    (Repo_io.Repo_files.read_bytes (Home_tile.art_template g))

let read_arts () =
  List.fold_right
    (fun g acc ->
      Result.bind (read_art (tile_of g)) (fun t -> Result.map (List.cons t) acc))
    games (Ok [])

let title_name choice = "Pokémon " ^ Game_choice.name choice

let upload home_arts choice =
  let tile = tile_of choice in
  Option.map
    (fun png -> (choice, tile, Effects.upload_template png))
    (List.assoc_opt tile home_arts)

let title (choice, tile, _) : Switch.Running_game.title =
  { name = title_name choice; shows = Home_tile.on_tile tile }

let probes (_, tile, art) = Home_tile.probes tile ~art

let with_option game e =
  Printf.sprintf "%s (the run's game, --options %s=%s)" e Game_choice.key
    (String.lowercase_ascii (Game_choice.name game))

let check ~game ~home_arts ~log ~picture =
  let uploaded = List.filter_map (upload home_arts) games in
  let tile = Home_tile.tile_color (tile_of game) in
  let steps =
    Switch.Running_game.live_game_steps ~log ~picture ~tile
      (List.map title uploaded)
  in
  let home = Switch.Home_screen.probes ~picture tile in
  Effects.with_probes
    (home @ List.concat_map probes uploaded)
    (fun () ->
      Result.map_error (with_option game)
        (Switch.Running_game.check steps ~name:(title_name game)))
