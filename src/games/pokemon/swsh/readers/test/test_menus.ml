(* Tests SwSh's menu, options, save, dialog and fade readers on Shield console B
   frames (fixtures/menus.probes.jsonl). The X menu and Motostoke Stadium's dome
   shifted in colour (fixtures/menus.shifted.probes.jsonl, named
   <shift>/<frame>) read the same, and the headroom test prints how far they sit
   from each limit. *)

open OUnit2
open Matchers
open Swsh_readers

let frames =
  Image_probe_fixtures.read_image_probes "fixtures/menus.probes.jsonl"
  |> List.map (fun (name, probes) ->
         (name, ({ seq = 1; t_ms = 0.; probes } : Effects.measurements)))

let frame name = List.assoc name frames

let shifted =
  Image_probe_fixtures.read_image_probes "fixtures/menus.shifted.probes.jsonl"
  |> List.map (fun (name, probes) ->
         (name, ({ seq = 1; t_ms = 0.; probes } : Effects.measurements)))

let shifts = 9
let menu_frames = [ "main-menu.jpg"; "menu-on-options.jpg" ]
let dome_frames = [ "motostoke-dome.jpg"; "motostoke-dome-above-200.jpg" ]

let test_main_menu _ =
  assert_bool "living room not main menu"
    (not (Main_menu.shown (frame "living-room.jpg")));
  assert_bool "x menu shown" (Main_menu.shown (frame "main-menu.jpg"));
  assert_bool "menu on options shown"
    (Main_menu.shown (frame "menu-on-options.jpg"));
  assert_bool "options not main menu"
    (not (Main_menu.shown (frame "options-top.jpg")));
  assert_bool "save not main menu"
    (not (Main_menu.shown (frame "save-prompt.jpg")));
  List.iter
    (fun name ->
      assert_bool (name ^ " not main menu") (not (Main_menu.shown (frame name))))
    dome_frames

let test_main_menu_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int
       (shifts * (List.length menu_frames + List.length dome_frames)));
  List.iter
    (fun (path, m) ->
      let menu = List.mem (Filename.basename path) menu_frames in
      assert_that (Main_menu.shown m)
        (equal_to ~printer:string_of_bool ~msg:path menu))
    shifted

let band_stats names =
  List.filter_map
    (fun (path, m) ->
      if List.mem (Filename.basename path) names then
        Switch.Box_color.read m "swsh.main_menu_red"
      else None)
    (frames @ shifted)

let low f l = List.fold_left (fun a s -> Float.min a (f s)) Float.infinity l
let high f l = List.fold_left (fun a s -> Float.max a (f s)) 0. l

(* The menu frames against every limit; the dome against the green and blue
   floors, which alone reject it once its red clears the red floor. *)
let test_main_menu_headroom _ =
  let menu = band_stats menu_frames in
  let dome = band_stats dome_frames in
  let red (s : Switch.Box_color.stats) = s.mean.r in
  let green (s : Switch.Box_color.stats) = s.mean.g in
  let blue (s : Switch.Box_color.stats) = s.mean.b in
  let spread (s : Switch.Box_color.stats) = Switch.Solid_color.sum s.stddev in
  Printf.printf
    "x menu band: red >= %.1f (limit 200), green %.1f..%.1f (limits 20..90), \
     blue %.1f..%.1f (limits 25..90), stddev sum <= %.1f (limit 20)\n"
    (low red menu) (low green menu) (high green menu) (low blue menu)
    (high blue menu) (high spread menu);
  Printf.printf
    "dome band: green <= %.1f (floor 20), blue <= %.1f (floor 25); %d of %d \
     reads with red >= 200, up to %.1f\n"
    (high green dome) (high blue dome)
    (List.length (List.filter (fun s -> red s >= 200.) dome))
    (List.length dome) (high red dome);
  assert_that (List.length menu)
    (equal_to ~printer:string_of_int ((shifts + 1) * List.length menu_frames))

let test_options_menu _ =
  let top = frame "options-top.jpg" in
  let mid = frame "options-mid.jpg" in
  assert_bool "options top shown" (Options_menu.shown top);
  assert_bool "living room not options"
    (not (Options_menu.shown (frame "living-room.jpg")));
  assert_equal (Some 0) (Options_menu.selected_row top);
  assert_equal (Some Options_menu.Mid) (Options_menu.selected_column top 0);
  assert_equal (Some 3) (Options_menu.selected_row mid);
  assert_equal (Some Options_menu.Left) (Options_menu.selected_column mid 3)

let test_save_screen _ =
  assert_equal Save_screen.Not_shown
    (Save_screen.read (frame "living-room.jpg"));
  assert_equal Save_screen.Not_shown (Save_screen.read (frame "main-menu.jpg"));
  assert_equal Save_screen.Prompt (Save_screen.read (frame "save-prompt.jpg"));
  assert_equal Save_screen.Saving_or_done
    (Save_screen.read (frame "saving.jpg"));
  assert_equal Save_screen.Saving_or_done (Save_screen.read (frame "saved.jpg"))

let station_menus =
  [ "station-crown-tundra.jpg"; "station-crown-tundra-gate.jpg" ]

let test_fades_and_dialogs _ =
  assert_equal Fade.Black (Fade.read (frame "door-iris-wipe.jpg"));
  assert_equal Dialog_box.No_dialog
    (Dialog_box.read (frame "door-iris-wipe.jpg"));
  assert_equal Fade.None (Fade.read (frame "white-dialog.jpg"));
  assert_equal Dialog_box.White_dialog
    (Dialog_box.read (frame "white-dialog.jpg"));
  List.iter
    (fun (name, m) ->
      (* New-game screens have solid white margins/bottom and are never
         evaluated by [Fade] or [Dialog_box] during gameplay. *)
      if not (String.starts_with ~prefix:"new_game_" name) then (
        if name <> "door-iris-wipe.jpg" then
          assert_equal ~msg:name Fade.None (Fade.read m);
        if
          (not
             (List.mem name [ "white-dialog.jpg"; "uniform-number-dialog.jpg" ]))
          && not (List.mem name station_menus)
        then assert_equal ~msg:name Dialog_box.No_dialog (Dialog_box.read m)))
    frames

let test_battle_menu _ =
  assert_equal (Some 0) (Battle_menu.selected_slot (frame "battle-menu.jpg"));
  assert_bool "battle menu shown" (Battle_menu.shown (frame "battle-menu.jpg"));
  List.iter
    (fun (name, m) ->
      if name <> "battle-menu.jpg" then
        assert_bool (name ^ " not battle menu") (not (Battle_menu.shown m)))
    frames

let test_station_menu _ =
  List.iter
    (fun name ->
      assert_bool
        (name ^ " station menu shown")
        (Station_menu.shown (frame name));
      (* The gate staff's question sits in the dark box, the DLC staff's in the
         white one. *)
      assert_bool (name ^ " dialog shown")
        (Dialog_box.read (frame name) <> Dialog_box.No_dialog))
    station_menus;
  List.iter
    (fun (name, m) ->
      if not (List.mem name station_menus) then
        assert_bool (name ^ " not station menu") (not (Station_menu.shown m)))
    frames

let test_new_game_screen _ =
  assert_equal (Some 0)
    (New_game_screen.language_slot (frame "new_game_language.jpg"));
  assert_equal (Some 1) (New_game_screen.look_slot (frame "new_game_look.jpg"));
  assert_bool "confirm yes shown"
    (New_game_screen.confirm_yes (frame "new_game_confirm.jpg"));
  List.iter
    (fun (name, m) ->
      if name <> "new_game_language.jpg" then
        assert_equal ~msg:name None (New_game_screen.language_slot m);
      if name <> "new_game_look.jpg" then
        assert_equal ~msg:name None (New_game_screen.look_slot m);
      if name <> "new_game_confirm.jpg" then
        assert_bool
          (name ^ " not confirm yes")
          (not (New_game_screen.confirm_yes m)))
    frames

(* The Switch's number keyboard (Switch.Number_keyboard, tested on its own
   captures in core/switch): no SwSh frame here reads as it with OK lit, not
   the uniform number dialog that opens it nor the save screens, whose teal sits
   over the OK key's place. *)
let test_number_keyboard_ok_unlit _ =
  List.iter
    (fun (name, m) ->
      assert_that
        (Switch.Number_keyboard.ok_lit m)
        (equal_to ~printer:string_of_bool
           ~msg:(name ^ ": number keyboard OK lit")
           false))
    frames

let () =
  run_test_tt_main
    ("SwSh menu readers"
    >::: [
           "main menu" >:: test_main_menu;
           "main menu shifted" >:: test_main_menu_shifted;
           "main menu headroom" >:: test_main_menu_headroom;
           "options menu" >:: test_options_menu;
           "save screen" >:: test_save_screen;
           "fades and dialogs" >:: test_fades_and_dialogs;
           "battle menu" >:: test_battle_menu;
           "station menu" >:: test_station_menu;
           "number keyboard OK unlit" >:: test_number_keyboard_ok_unlit;
           "new game screen" >:: test_new_game_screen;
         ])
