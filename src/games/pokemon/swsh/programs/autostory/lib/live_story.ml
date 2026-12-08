open Swsh_readers
module Walk = Swsh_actions.Screen_walk

let probes ~picture =
  Main_menu.probes ~picture
  @ Options_menu.probes ~picture
  @ Save_screen.probes ~picture
  @ Dialog_box.probes ~picture @ Fade.probes ~picture
  @ Battle_menu.probes ~picture
  @ Station_menu.probes ~picture
  @ Overworld_flow.probes ~picture
  @ Y_comm_icon.probes ~picture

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

let read_options_screen () : Set_options.screen =
  match Switch.Fresh_frame.read () with
  | None -> empty_options
  | Some m -> options_of_measurements m

let empty_mash : Mash_control.screen =
  { main_menu = false; battle_slot = None; dialog = No_dialog; fade = None }

let mash_of_measurements m : Mash_control.screen =
  {
    main_menu = Main_menu.shown m;
    battle_slot = Battle_menu.selected_slot m;
    dialog = Dialog_box.read m;
    fade = Fade.read m;
  }

let read_mash_screen () : Mash_control.screen =
  match Switch.Fresh_frame.read () with
  | None -> empty_mash
  | Some m -> mash_of_measurements m

let default_mash_timeout_ms = 300_000

let run_builtin menu_steps mash_steps dialogue (event : Swsh_engine.Plan.event)
    =
  match event.kind with
  | Save -> Menu_control.save_game menu_steps
  | Talk -> Mash_control.talk mash_steps ~timeout_ms:default_mash_timeout_ms
  | Answer yes -> Live_dialogue.answer dialogue ~prompt_name:event.way ~yes
  | Scene -> Live_dialogue.scene dialogue ~objective_name:event.way
  | Named_action _ | Game _ ->
      Error (Engine_run.Failure.cause ~repeats:true "unsupported" event.id)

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

let max_channel = 255

let any_tile_color : Switch.Home_screen.tile_color =
  { min = (0, 0, 0); max = (max_channel, max_channel, max_channel) }

let new_game_probes ~picture =
  Switch.Home_screen.probes ~picture any_tile_color
  @ New_game_screen.probes ~picture
  @ Switch.Keyboard_typing.probes

let resolve_new_game_choices ~options args =
  let module Choices = Swsh_actions.New_game_choices in
  let ( let* ) = Result.bind in
  let* from_plan = Choices.of_args args in
  Choices.over_options options from_plan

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

let run_new_game ~options ~picture ~log _ args =
  match resolve_new_game_choices ~options args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok choices ->
      let steps = mk_new_game_steps ~picture ~log in
      Effects.with_probes (new_game_probes ~picture) (fun () ->
          New_game.run steps choices)

let default_catch_balls = 20
let default_catch_timeout_ms = 300_000
let station_check_timeout_ms = 20_000

let read_station_screen () : Verify_crown_tundra.screen =
  match Switch.Fresh_frame.read () with
  | None -> { dialog = No_dialog; station_menu = false }
  | Some m ->
      { dialog = Dialog_box.read m; station_menu = Station_menu.shown m }

let mk_station_steps ~log : Verify_crown_tundra.game_steps =
  {
    read_screen = read_station_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let run_catch_wild mash_steps _ _ =
  Catch_pokemon.run mash_steps ~max_balls:default_catch_balls
    ~timeout_ms:default_catch_timeout_ms

let face_tap_ms = 150
let face_settle_ms = 300

let face heading =
  Live_stick.tilt ~code:"face" ~release_ms:face_settle_ms heading face_tap_ms

let talk_to_battle mash_steps () : (Swsh_actions.Talk_facing.talk, _) result =
  match
    Mash_control.talk ~until_battle:true mash_steps
      ~timeout_ms:default_mash_timeout_ms
  with
  | Ok () -> Ok Talked
  | Error { code; _ } when code = Mash_control.no_text_code -> Ok Nobody_there
  | Error _ as e -> e

let talk_until_battle ~log mash_steps _ args =
  match Swsh_actions.Talk_facing.faces_of_args args with
  | Error msg -> Error (Engine_run.Failure.cause ~repeats:true "bad_args" msg)
  | Ok faces ->
      Swsh_actions.Talk_facing.run
        { face; talk = talk_to_battle mash_steps; log }
        ~faces

(* A scene can hold the camera for seconds before its first line; the plan
   names the wait. *)
let await_battle mash_steps _ args =
  match Json_field.find "open_timeout_ms" args with
  | Some (`Int open_timeout_ms) ->
      Mash_control.await_scene ~until_battle:true ~open_timeout_ms mash_steps
        ~timeout_ms:default_mash_timeout_ms
  | _ ->
      Error
        (Engine_run.Failure.cause ~repeats:true "bad_args" "open_timeout_ms")

let uniform_timeout_ms = 120_000

let run_uniform_number ~picture ~log _ _ =
  let ok_lit () =
    Option.fold ~none:false ~some:Switch.Number_keyboard.ok_lit
      (Switch.Fresh_frame.read ())
  in
  let steps : Uniform_number.game_steps =
    { ok_lit; submit = submit_cmds; now = Effects.now; log }
  in
  Effects.with_probes (Switch.Number_keyboard.probes ~picture) (fun () ->
      Uniform_number.run steps ~timeout_ms:uniform_timeout_ms)

let crown_tundra_action run station_steps _ _ =
  run station_steps ~timeout_ms:station_check_timeout_ms

let game_actions ~options ~picture ~log ~menu_steps ~options_steps ~mash_steps
    ~station_steps ~dialogue =
  let board destination =
    crown_tundra_action (Verify_crown_tundra.board ~destination) station_steps
  in
  [
    ("new_game", run_new_game ~options ~picture ~log);
    ("set_options", fun _ _ -> Set_options.run options_steps);
    ("use_potion", fun _ _ -> Menu_control.use_potion menu_steps);
    ("deposit_party", Box_deposit.action menu_steps);
    ("withdraw_party", Box_withdraw.action menu_steps);
    ("walk_at_onix", Live_onix.run_walk_at_onix ~picture ~log);
    ("choose_move", Live_onix.choose_move mash_steps);
    ("enter_uniform_number", run_uniform_number ~picture ~log);
    ("catch_wild", run_catch_wild mash_steps);
    ("talk_until_battle", talk_until_battle ~log mash_steps);
    ("await_battle", await_battle mash_steps);
    ("grass_battles", Live_grass.action mash_steps);
    ("fly_taxi", Live_taxi.action ~log menu_steps mash_steps);
    (Cup_spin.action_name, Cup_spin.action { submit = submit_cmds; log });
    ( "verify_crown_tundra",
      crown_tundra_action Verify_crown_tundra.run station_steps );
    ("board_crown_tundra", board "Crown Tundra Station");
    ("board_wild_area_station", board "Wild Area Station");
    (Live_dialogue.talk_action, Live_dialogue.talk_to_choice dialogue);
  ]
  @ Live_switch.actions mash_steps

let mk_options_steps ~log : Set_options.game_steps =
  {
    read_screen = read_options_screen;
    submit = submit_cmds;
    now = Effects.now;
    log;
  }

let mk_mash_steps ~menu_steps ~log : Mash_control.game_steps =
  {
    read_screen = read_mash_screen;
    submit = submit_cmds;
    close_menu = (fun () -> Menu_control.close_menu menu_steps);
    now = Effects.now;
    log;
  }

let make_steps ~options ~picture ~log ~menu_steps ~dialogue :
    Story_checkpoint.game_steps =
  let options_steps = mk_options_steps ~log in
  let mash_steps = mk_mash_steps ~menu_steps ~log in
  let station_steps = mk_station_steps ~log in
  let walk : Walk.game_steps =
    {
      submit = submit_one;
      race = Live_walk_screen.race_one;
      confirm_control = (fun () -> Menu_control.confirm_control menu_steps);
      read_screen = Live_walk_screen.read_walk_screen;
      watch_area_banner =
        (fun walk -> Effects.with_probes (Area_banner.probes ~picture) walk);
      log;
    }
  in
  {
    walk;
    mash_until_overworld =
      (fun ~flee ~b_after_a ~timeout_ms ->
        Mash_control.mash_until_overworld ~flee mash_steps ~b_after_a
          ~timeout_ms:(Option.value ~default:default_mash_timeout_ms timeout_ms));
    open_menu = (fun () -> Menu_control.open_menu menu_steps);
    align_camera = Live_camera.align ~picture ~log;
    herd_wooloo = Live_herd.run ~picture ~log ~mash_steps;
    load_map = Route_maps.load;
    game_actions =
      game_actions ~options ~picture ~log ~menu_steps ~options_steps ~mash_steps
        ~station_steps ~dialogue;
    read_position = (fun () -> None);
    run_builtin = run_builtin menu_steps mash_steps dialogue;
    save = (fun () -> Menu_control.save_game menu_steps);
    log;
  }

let run ?on_event ?save_end ?(options = Run_options.none) ~picture ~log
    (plan : Swsh_engine.Plan.t) =
  let menu_steps = Live_menu.game_steps ~log in
  let close_menu () = Menu_control.close_menu menu_steps in
  let play dialogue =
    let steps = make_steps ~options ~picture ~log ~menu_steps ~dialogue in
    Story_checkpoint.run ?on_event ?save_end steps plan
  in
  Effects.with_probes (probes ~picture) (fun () ->
      Live_dialogue.with_dialogue ~picture ~events:plan.checkpoint.events
        ~close_menu play)

let enter_save ~log ~picture =
  Effects.with_probes (Main_menu.probes ~picture) (fun () ->
      Menu_control.enter_save (Live_menu.game_steps ~log))
  |> Result.map_error (fun (c : Engine_run.Failure.cause) -> c.detail)
