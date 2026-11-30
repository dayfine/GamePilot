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

let fresh_frame_ms = 500

let fresh () =
  let t0 = Effects.now () in
  match
    Effects.await ~timeout_ms:fresh_frame_ms (fun (m : Effects.measurements) ->
        m.t_ms > t0)
  with
  | Holds m -> Some m
  | Timeout -> Effects.read ()

let lit_home m =
  match Switch.Home_screen.read m with
  | Home _ -> true
  | Home_dimmed | User_select | Elsewhere -> false

let screen_of m : New_game.screen =
  {
    home = lit_home m;
    language_row = Language_list.highlighted_row m;
    label_row = Language_list.label_row m;
    look_picker = New_game_screens.look_picker_shown m;
    look = New_game_screens.highlighted_look m;
    keyboard_cursor = Switch.Code_keyboard.cursor m;
    text_pixels = Switch.Keyboard_typing.text_pixels m;
    ready_row = New_game_screens.ready_row m;
  }

let read_screen () =
  Option.fold ~none:New_game.nothing ~some:screen_of (fresh ())

let home_walk : Switch.Home_title.walk =
  {
    first = { button = Home; hold_ms = 160; cooldown_ms = 960 };
    next = { button = Right; hold_ms = 80; cooldown_ms = 500 };
    tiles = 8;
  }

let title_shows () =
  Option.fold ~none:false ~some:Violet_home_tile.on_violet_tile (fresh ())

let launch ~log ~picture () =
  let color = Violet_home_tile.tile_color in
  log "SV launch: closing the running game, if any.";
  let* () = Switch.Game_entry.close_game ~log ~picture color in
  let* tile =
    Switch.Home_title.find_tile
      { title_shows; press = Switch.Timed_press.press; log }
      home_walk ~name:"Pokémon Violet"
  in
  log (Printf.sprintf "SV launch: launching Violet, HOME's tile %d." (tile + 1));
  Switch.Game_entry.start_game ~log ~picture ~game_slot:0 ~user_slot:0 color

let game_steps ~picture ~log : New_game.game_steps =
  {
    read_screen;
    submit = (fun cs -> ignore (Effects.submit cs : Wire.batch_done));
    launch = launch ~log ~picture;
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
