(* Tests SwSh's menu, options, save, dialog and fade readers on Shield console B
   frames (scenes/menus, probed into fixtures/scenes.probes.jsonl). The X menu
   and Motostoke Stadium's dome shifted in colour
   (fixtures/menus.shifted.probes.jsonl, named <shift>/<frame>) read the same,
   and the headroom test prints how far they sit from each limit. *)

open OUnit2
open Matchers
open Swsh_readers
module Scenes = Reader_test_scenes

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()
let theme_frames = (Scenes.theme_frames ~theme:"menus" scenes).in_theme
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let frames =
  List.map
    (fun (f : Scenes.scene_frame) -> (f.name ^ ".jpg", measurements f.probes))
    theme_frames

let frame name = List.assoc name frames

let shifted =
  Image_probe_fixtures.read_image_probes "fixtures/menus.shifted.probes.jsonl"
  |> List.map (fun (name, probes) -> (name, measurements probes))

let shifts = 9
let menu_frames = [ "main-menu.jpg"; "menu-on-options.jpg" ]
let dome_frames = [ "motostoke-dome.jpg"; "motostoke-dome-above-200.jpg" ]

let station_menus =
  [ "station-crown-tundra.jpg"; "station-crown-tundra-gate.jpg" ]

let run_theme expected check =
  match Scenes.check_theme ~theme:"menus" ~frames:scenes ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let check_bool read (frame : Scenes.scene_frame) want =
  let got = read (measurements frame.probes) in
  if got = want then Ok ()
  else Error (Printf.sprintf "expected %b, got %b" want got)

let all_names =
  [
    "battle-menu";
    "door-iris-wipe";
    "living-room";
    "main-menu";
    "menu-on-options";
    "motostoke-dome";
    "motostoke-dome-above-200";
    "new_game_confirm";
    "new_game_language";
    "new_game_look";
    "options-mid";
    "options-top";
    "save-prompt";
    "saved";
    "saving";
    "station-crown-tundra";
    "station-crown-tundra-gate";
    "uniform-number-dialog";
    "white-dialog";
  ]

let expect_only positives =
  List.map (fun name -> (name, List.mem name positives)) all_names

let test_main_menu _ =
  run_theme
    (expect_only [ "main-menu"; "menu-on-options" ])
    (check_bool Main_menu.shown)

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
  run_theme
    (expect_only [ "options-mid"; "options-top" ])
    (check_bool Options_menu.shown);
  let top = frame "options-top.jpg" in
  let mid = frame "options-mid.jpg" in
  assert_equal (Some 0) (Options_menu.selected_row top);
  assert_equal (Some Options_menu.Mid) (Options_menu.selected_column top 0);
  assert_equal (Some 3) (Options_menu.selected_row mid);
  assert_equal (Some Options_menu.Left) (Options_menu.selected_column mid 3)

let test_save_screen _ =
  let expected =
    List.map
      (fun name ->
        let state =
          match name with
          | "save-prompt" -> Save_screen.Prompt
          | "saving" | "saved" -> Save_screen.Saving_or_done
          | _ -> Save_screen.Not_shown
        in
        (name, state))
      all_names
  in
  run_theme expected (fun (f : Scenes.scene_frame) want ->
      let got = Save_screen.read (measurements f.probes) in
      if got = want then Ok () else Error "unexpected Save_screen state")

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
  run_theme (expect_only [ "battle-menu" ]) (check_bool Battle_menu.shown);
  assert_equal (Some 0) (Battle_menu.selected_slot (frame "battle-menu.jpg"))

let test_station_menu _ =
  run_theme
    (expect_only [ "station-crown-tundra"; "station-crown-tundra-gate" ])
    (check_bool Station_menu.shown);
  List.iter
    (fun name ->
      (* The gate staff's question sits in the dark box, the DLC staff's in the
         white one. *)
      assert_bool (name ^ " dialog shown")
        (Dialog_box.read (frame name) <> Dialog_box.No_dialog))
    station_menus

let test_new_game_screen _ =
  let expected =
    List.map
      (fun name ->
        let want =
          match name with
          | "new_game_language" -> (Some 0, None, false)
          | "new_game_look" -> (None, Some 1, false)
          | "new_game_confirm" -> (None, None, true)
          | _ -> (None, None, false)
        in
        (name, want))
      all_names
  in
  run_theme expected (fun (f : Scenes.scene_frame) want ->
      let m = measurements f.probes in
      let got =
        ( New_game_screen.language_slot m,
          New_game_screen.look_slot m,
          New_game_screen.confirm_yes m )
      in
      if got = want then Ok () else Error "unexpected New_game_screen reading")

(* The Switch's number keyboard (Switch.Number_keyboard, tested on its own
   captures in core/switch): no SwSh frame here reads as it with OK lit, not
   the uniform number dialog that opens it nor the save screens, whose teal sits
   over the OK key's place. *)
let test_number_keyboard_ok_unlit _ =
  run_theme (expect_only []) (check_bool Switch.Number_keyboard.ok_lit)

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
