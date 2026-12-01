open Sv_readers

type templates = { label : string; home_title : string }

let ( let* ) = Result.bind

let read_templates (c : Sv_actions.New_game_choices.t) =
  let* label =
    Repo_io.Repo_files.read_bytes (Language_list.label_template c.language)
  in
  let* home_title =
    Repo_io.Repo_files.read_bytes Violet_home_tile.title_template
  in
  Ok { label; home_title }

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

let violet : Switch.Launch_by_title.game =
  {
    title = "Pokémon Violet";
    short_name = "Violet";
    tile_color = Violet_home_tile.tile_color;
    title_shows = Violet_home_tile.on_violet_tile;
  }

let game_steps ~picture ~log : New_game.game_steps =
  {
    read_screen;
    submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
    launch =
      Switch.Launch_by_title.launch ~log ~log_prefix:"SV launch" ~picture violet;
    now = Effects.now;
    log;
  }

let probes ~picture ~label ~home_title =
  Switch.Home_screen.probes ~picture Violet_home_tile.tile_color
  @ Violet_home_tile.probes ~title:home_title
  @ Language_list.probes ~picture ~label
  @ New_game_screens.probes ~picture
  @ Switch.Keyboard_typing.probes

let run ~picture ~log t choices =
  let label = Effects.upload_template t.label
  and home_title = Effects.upload_template t.home_title in
  Effects.with_probes (probes ~picture ~label ~home_title) (fun () ->
      New_game.run (game_steps ~picture ~log) choices)
