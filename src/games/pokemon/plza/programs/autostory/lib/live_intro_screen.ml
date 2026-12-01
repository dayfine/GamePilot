open Plza_readers
module Intro = Plza_story.New_game_intro

let probes ~picture ~home_title =
  Switch.Home_screen.probes ~picture Game_reload.tile_color
  @ Switch_home_tile.probes ~title:home_title
  @ Intro_screens.probes ~picture
  @ Switch.Keyboard_typing.probes
  @ Confirm_choices.probes ~picture

let screen_of m : Plza_story.New_game_screen.t =
  {
    home = Switch.Home_screen.lit m;
    language_entry = Intro_screens.language_entry m;
    look_picker = Intro_screens.look_picker_shown m;
    look = Intro_screens.highlighted_look m;
    name_keyboard = Intro_screens.name_keyboard_shown m;
    keyboard_cursor = Switch.Code_keyboard.cursor m;
    text_pixels = Switch.Keyboard_typing.text_pixels m;
    confirm_choices = Option.is_some (Confirm_choices.read m);
  }

let read_screen () =
  Option.fold ~none:Plza_story.New_game_screen.nothing ~some:screen_of
    (Switch.Fresh_frame.read ())

let plza : Switch.Launch_by_title.game =
  {
    title = "Pokémon Legends: Z-A";
    short_name = "PLZA";
    tile_color = Game_reload.tile_color;
    title_shows = Switch_home_tile.on_plza_tile;
  }

let launch ~log ~picture =
  Switch.Launch_by_title.launch ~log ~log_prefix:"AutoStory launch" ~picture
    plza

let game_steps ~picture ~log : Intro.game_steps =
  {
    read_screen;
    submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
    launch = launch ~log ~picture;
    now = Effects.now;
    log;
  }

let run ~picture ~log ~home_title choices =
  Effects.with_probes (probes ~picture ~home_title) (fun () ->
      Intro.run (game_steps ~picture ~log) choices)
