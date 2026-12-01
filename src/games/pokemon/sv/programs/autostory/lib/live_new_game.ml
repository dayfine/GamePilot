open Sv_readers

type templates = { game : Home_tile.game; label : string; home_title : string }

let ( let* ) = Result.bind

let tile_game : Sv_actions.Game_choice.t -> Home_tile.game = function
  | Scarlet -> Scarlet
  | Violet -> Violet

let read_templates ~game (c : Sv_actions.New_game_choices.t) =
  let game = tile_game game in
  let* label =
    Repo_io.Repo_files.read_bytes (Language_list.label_template c.language)
  in
  let* home_title =
    Repo_io.Repo_files.read_bytes (Home_tile.title_template game)
  in
  Ok { game; label; home_title }

let screen_of m : New_game.screen =
  {
    home = Switch.Home_screen.lit m;
    language_row = Language_list.highlighted_row m;
    label_row = Language_list.label_row m;
    look_picker = New_game_screens.look_picker_shown m;
    look = New_game_screens.highlighted_look m;
    keyboard_cursor = Switch.Code_keyboard.cursor m;
    text_pixels = Switch.Keyboard_typing.text_pixels m;
    ready_row = New_game_screens.ready_row m;
  }

let read_screen () =
  Option.fold ~none:New_game.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let launch_game (game : Home_tile.game) : Switch.Launch_by_title.game =
  let short_name =
    match game with Scarlet -> "Scarlet" | Violet -> "Violet"
  in
  {
    title = "Pokémon " ^ short_name;
    short_name;
    tile_color = Home_tile.tile_color game;
    title_shows = Home_tile.on_tile game;
  }

let game_steps ~picture ~log game : New_game.game_steps =
  {
    read_screen;
    submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
    launch =
      Switch.Launch_by_title.launch ~log ~log_prefix:"SV launch" ~picture
        (launch_game game);
    now = Effects.now;
    log;
  }

let probes ~picture ~label ~home_title game =
  Switch.Home_screen.probes ~picture (Home_tile.tile_color game)
  @ Home_tile.probes game ~title:home_title
  @ Language_list.probes ~picture ~label
  @ New_game_screens.probes ~picture
  @ Switch.Keyboard_typing.probes

let run ~picture ~log t choices =
  let label = Effects.upload_template t.label
  and home_title = Effects.upload_template t.home_title in
  Effects.with_probes (probes ~picture ~label ~home_title t.game) (fun () ->
      New_game.run (game_steps ~picture ~log t.game) choices)
