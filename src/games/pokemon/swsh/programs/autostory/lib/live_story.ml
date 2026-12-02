open Swsh_readers
module Walk = Swsh_actions.Screen_walk

let probes ~picture =
  Main_menu.probes ~picture
  @ Options_menu.probes ~picture
  @ Save_screen.probes ~picture
  @ Dialog_box.probes ~picture @ Fade.probes ~picture
  @ Battle_menu.probes ~picture
  @ Station_menu.probes ~picture

let submit_cmds cmds = ignore (Effects.submit cmds)
let submit_one cmd = submit_cmds [ cmd ]

let empty_options : Set_options.screen =
  {
    main_menu = false;
    options_shown = false;
    selected_row = None;
    selected_column = None;
    save_screen = Not_shown;
  }

let options_of_measurements m : Set_options.screen =
  let selected_row = Options_menu.selected_row m in
  let selected_column =
    Option.bind selected_row (Options_menu.selected_column m)
  in
  {
    main_menu = Main_menu.shown m;
    options_shown = Options_menu.shown m;
    selected_row;
    selected_column;
    save_screen = Save_screen.read m;
  }

let read_menu_screen () : Menu_ops.screen =
  match Switch.Fresh_frame.read () with
  | None -> { main_menu = false; save_screen = Not_shown }
  | Some m ->
      { main_menu = Main_menu.shown m; save_screen = Save_screen.read m }

let read_options_screen () : Set_options.screen =
  match Switch.Fresh_frame.read () with
  | None -> empty_options
  | Some m -> options_of_measurements m

let empty_mash : Mash_control.screen =
  { main_menu = false; battle_menu = false; dialog = No_dialog; fade = None }

let mash_of_measurements m : Mash_control.screen =
  {
    main_menu = Main_menu.shown m;
    battle_menu = Battle_menu.shown m;
    dialog = Dialog_box.read m;
    fade = Fade.read m;
  }

let read_mash_screen () : Mash_control.screen =
  match Switch.Fresh_frame.read () with
  | None -> empty_mash
  | Some m -> mash_of_measurements m

let classify_dialog m : Walk.observation =
  match Dialog_box.read m with
  | White_dialog | Black_dialog -> Endpoint Dialog
  | No_dialog -> Overworld

let classify_walk m : Walk.observation =
  if Battle_menu.shown m then Battle
  else
    match Fade.read m with
    | Black -> Endpoint Fade_black
    | White -> Endpoint Fade_white
    | None -> classify_dialog m

let read_walk_screen () : Walk.screen =
  match Switch.Fresh_frame.read () with
  | None -> { at_ms = Effects.now (); observation = Unknown }
  | Some m -> { at_ms = m.t_ms; observation = classify_walk m }

let read_station_screen () : Verify_crown_tundra.screen =
  match Switch.Fresh_frame.read () with
  | None -> { main_menu = false; dialog = No_dialog; station_menu = false }
  | Some m ->
      {
        main_menu = Main_menu.shown m;
        dialog = Dialog_box.read m;
        station_menu = Station_menu.shown m;
      }

let default_mash_timeout_ms = 300_000
let station_check_timeout_ms = 20_000
let talk_release_ms = 400
let talk_open_timeout_ms = 2_500
let catch_max_balls = 20

let run_talk mash_steps =
  let inp : Mash_control.screen Switch.Menu_input.game_steps =
    { read_screen = read_mash_screen; submit = submit_cmds; now = Effects.now }
  in
  Switch.Menu_input.press inp Wire.A talk_release_ms;
  let opened =
    Switch.Menu_input.wait_for inp ~timeout_ms:talk_open_timeout_ms (fun s ->
        s.dialog <> No_dialog || s.fade <> None)
  in
  if not opened then
    Error
      (Engine_run.Failure.cause "talk_no_text"
         "A did not open a dialog or scene")
  else
    Mash_control.mash_until_overworld mash_steps ~b_after_a:false
      ~timeout_ms:default_mash_timeout_ms

let run_builtin menu_steps mash_steps (event : Swsh_engine.Plan.event) =
  match event.kind with
  | Save -> Menu_ops.save_game menu_steps
  | Talk -> run_talk mash_steps
  | _ -> Error (Engine_run.Failure.cause ~repeats:true "unsupported" event.id)

let run_catch mash_steps _ _ =
  Catch_pokemon.run mash_steps ~max_balls:catch_max_balls
    ~timeout_ms:default_mash_timeout_ms

let run_verify_station station_steps _ _ =
  Verify_crown_tundra.run station_steps ~timeout_ms:station_check_timeout_ms

let run_board_station station_steps _ _ =
  Verify_crown_tundra.board station_steps ~timeout_ms:station_check_timeout_ms

let empty_new_game : New_game.screen =
  {
    home = false;
    language_slot = None;
    look_slot = None;
    keyboard_cursor = None;
    text_pixels = 0;
    confirm_yes = false;
  }

let new_game_of_measurements m : New_game.screen =
  {
    home = Switch.Home_screen.lit m;
    language_slot = New_game_screen.language_slot m;
    look_slot = New_game_screen.look_slot m;
    keyboard_cursor = Switch.Code_keyboard.cursor m;
    text_pixels = Switch.Keyboard_typing.text_pixels m;
    confirm_yes = New_game_screen.confirm_yes m;
  }

let read_new_game_screen () =
  Option.fold ~none:empty_new_game ~some:new_game_of_measurements
    (Switch.Fresh_frame.read ())

let string_arg args key default =
  match List.assoc_opt key args with Some (`String s) -> s | _ -> default

let int_arg args key default =
  match List.assoc_opt key args with Some (`Int n) -> n | _ -> default

let max_rgb = 255

let any_tile_color : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (max_rgb, max_rgb, max_rgb) }

let new_game_probes ~picture =
  Switch.Home_screen.probes ~picture any_tile_color
  @ New_game_screen.probes ~picture
  @ Switch.Keyboard_typing.probes

let mk_new_game_steps ~picture ~log : New_game.game_steps =
  let launch () =
    Switch.Game_entry.start_game ~log ~picture ~game_slot:1 ~user_slot:0
      any_tile_color
  in
  {
    read_screen = read_new_game_screen;
    submit = submit_cmds;
    launch;
    now = Effects.now;
    log;
  }

let run_new_game ~picture ~log _ args =
  let language = string_arg args "language" "en" in
  let look = int_arg args "look" 1 in
  let name = string_arg args "name" "Shield" in
  let steps = mk_new_game_steps ~picture ~log in
  Effects.with_probes (new_game_probes ~picture) (fun () ->
      New_game.run steps ~language ~look ~name)

let game_actions ~picture ~log ~options_steps ~mash_steps ~station_steps =
  [
    ("new_game", run_new_game ~picture ~log);
    ("set_options", fun _ _ -> Set_options.run options_steps);
    ("catch_wild", run_catch mash_steps);
    ("verify_crown_tundra", run_verify_station station_steps);
    ("board_crown_tundra", run_board_station station_steps);
  ]

let mk_menu_steps ~log : Menu_ops.game_steps =
  {
    read_screen = read_menu_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let mk_options_steps ~log : Set_options.game_steps =
  {
    read_screen = read_options_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let mk_mash_steps ~log : Mash_control.game_steps =
  {
    read_screen = read_mash_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let mk_station_steps ~log : Verify_crown_tundra.game_steps =
  {
    read_screen = read_station_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let make_steps ~picture ~log : Story_checkpoint.game_steps =
  let menu_steps = mk_menu_steps ~log in
  let options_steps = mk_options_steps ~log in
  let mash_steps = mk_mash_steps ~log in
  let station_steps = mk_station_steps ~log in
  let walk : Walk.game_steps =
    {
      submit = submit_one;
      confirm_control = (fun () -> Menu_ops.confirm_control menu_steps);
      read_screen = read_walk_screen;
    }
  in
  {
    walk;
    mash_until_overworld =
      (fun ~b_after_a ->
        Mash_control.mash_until_overworld mash_steps ~b_after_a
          ~timeout_ms:default_mash_timeout_ms);
    open_menu = (fun () -> Menu_ops.open_menu menu_steps);
    game_actions =
      game_actions ~picture ~log ~options_steps ~mash_steps ~station_steps;
    read_position = (fun () -> None);
    run_builtin = run_builtin menu_steps mash_steps;
    save = (fun () -> Menu_ops.save_game menu_steps);
    log;
  }

let run ?on_event ?save_end ~picture ~log plan =
  Effects.with_probes (probes ~picture) (fun () ->
      Story_checkpoint.run ?on_event ?save_end (make_steps ~picture ~log) plan)
