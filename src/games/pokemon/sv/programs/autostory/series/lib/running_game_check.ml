module Home_tile = Sv_readers.Home_tile
module Game_choice = Sv_actions.Game_choice

let tile_of : Game_choice.t -> Home_tile.game = function
  | Scarlet -> Scarlet
  | Violet -> Violet

let games = Game_choice.[ Scarlet; Violet ]

let read_title g =
  Result.map
    (fun png -> (g, png))
    (Repo_io.Repo_files.read_bytes (Home_tile.title_template g))

let read_titles () =
  List.fold_right
    (fun g acc ->
      Result.bind
        (read_title (tile_of g))
        (fun t -> Result.map (List.cons t) acc))
    games (Ok [])

let title_name choice = "Pokémon " ^ Game_choice.name choice

let upload home_titles choice =
  let tile = tile_of choice in
  Option.map
    (fun png -> (choice, tile, Effects.upload_template png))
    (List.assoc_opt tile home_titles)

let title (choice, tile, _) : Switch.Running_game.title =
  { name = title_name choice; shows = Home_tile.on_tile tile }

let probes (_, tile, title) = Home_tile.probes tile ~title

let with_option game e =
  Printf.sprintf "%s (the run's game, --options %s=%s)" e Game_choice.key
    (String.lowercase_ascii (Game_choice.name game))

let check ~game ~home_titles ~log ~picture =
  let uploaded = List.filter_map (upload home_titles) games in
  let tile = Home_tile.tile_color (tile_of game) in
  let steps =
    Switch.Running_game.live_game_steps ~log ~picture ~tile
      (List.map title uploaded)
  in
  Effects.with_probes (List.concat_map probes uploaded) (fun () ->
      Result.map_error (with_option game)
        (Switch.Running_game.check steps ~name:(title_name game)))
