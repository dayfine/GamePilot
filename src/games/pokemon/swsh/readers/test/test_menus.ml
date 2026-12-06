(* Tests SwSh's menu, options, save, dialog and fade readers on Shield console B
   frames (fixtures/menus.probes.jsonl). *)

open OUnit2
open Matchers
open Swsh_readers

let frames =
  Image_probe_fixtures.read_image_probes "fixtures/menus.probes.jsonl"
  |> List.map (fun (name, probes) ->
         (name, ({ seq = 1; t_ms = 0.; probes } : Effects.measurements)))

let frame name = List.assoc name frames

let test_main_menu _ =
  assert_bool "living room not main menu"
    (not (Main_menu.shown (frame "living-room.jpg")));
  assert_bool "x menu shown" (Main_menu.shown (frame "main-menu.jpg"));
  assert_bool "menu on options shown"
    (Main_menu.shown (frame "menu-on-options.jpg"));
  assert_bool "options not main menu"
    (not (Main_menu.shown (frame "options-top.jpg")));
  assert_bool "save not main menu"
    (not (Main_menu.shown (frame "save-prompt.jpg")))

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

(* The sign-up desk's number keypad (2026-12-06): OK lit teal only once a digit
   is typed; grey on the empty keypad, and no teal beside grey keys on the
   dialog after it or on any other frame (the save screens' teal sits over the
   same OK strip, but their keys strip is teal too).

   Each frame is also read with its probes' means shifted as
   dev/reader_fixtures/shift_frame.py shifts a frame (brightness x0.9 and x1.1,
   each channel +-12, 10% toward grey), clamped to 0..255. Headroom on the lit
   frame (threshold; worst shift): red <= 60; 12.8 (grey10). Green >= 200;
   229.5 (bright90). Blue >= 160; 186.3 (bright90). Keys' channel gap <= 20;
   14 (bminus12). Keys' mean 60..140; about 86 (bright90) and 105 (bright110). *)
let clamp v = Float.min 255. (Float.max 0. v)

let shifts : (string * (Wire.rgb -> Wire.rgb)) list =
  let each f ({ r; g; b } : Wire.rgb) : Wire.rgb =
    { r = clamp (f r); g = clamp (f g); b = clamp (f b) }
  in
  [
    ("none", Fun.id);
    ("bright90", each (fun v -> v *. 0.9));
    ("bright110", each (fun v -> v *. 1.1));
    ("rplus12", fun c -> { c with r = clamp (c.r +. 12.) });
    ("rminus12", fun c -> { c with r = clamp (c.r -. 12.) });
    ("gplus12", fun c -> { c with g = clamp (c.g +. 12.) });
    ("gminus12", fun c -> { c with g = clamp (c.g -. 12.) });
    ("bplus12", fun c -> { c with b = clamp (c.b +. 12.) });
    ("bminus12", fun c -> { c with b = clamp (c.b -. 12.) });
    ("grey10", each (fun v -> v +. ((128. -. v) *. 0.1)));
  ]

let shifted shift (m : Effects.measurements) : Effects.measurements =
  let probe (id, result) =
    match (result : Wire.probe_result) with
    | Color_stats { mean; stddev } ->
        (id, Wire.Color_stats { mean = shift mean; stddev })
    | other -> (id, other)
  in
  { m with probes = List.map probe m.probes }

let test_uniform_keypad _ =
  List.iter
    (fun (shift_name, shift) ->
      List.iter
        (fun (name, m) ->
          assert_that
            (Uniform_keypad.ok_lit (shifted shift m))
            (equal_to ~printer:string_of_bool
               ~msg:
                 (Printf.sprintf "%s (%s) uniform keypad OK lit" name shift_name)
               (name = "uniform-keypad-lit.jpg")))
        frames)
    shifts

let () =
  run_test_tt_main
    ("SwSh menu readers"
    >::: [
           "main menu" >:: test_main_menu;
           "options menu" >:: test_options_menu;
           "save screen" >:: test_save_screen;
           "fades and dialogs" >:: test_fades_and_dialogs;
           "battle menu" >:: test_battle_menu;
           "station menu" >:: test_station_menu;
           "uniform keypad" >:: test_uniform_keypad;
           "new game screen" >:: test_new_game_screen;
         ])
