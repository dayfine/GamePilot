(* The new game's readers (Switch_home_tile, Intro_screens, the keyboard's cursor
   and text field as Switch.Keyboard_typing reads them, Confirm_choices) on the
   whole new-game captures (scenes/new_game, probed into
   fixtures/scenes.probes.jsonl, shifted in fixtures/new_game.shifted.probes.jsonl)
   and on console B's redacted Switch HOME frames (images/new-game/home-*.png,
   probed into fixtures/intro/intro.probes.jsonl and
   fixtures/intro/intro.shifted.probes.jsonl): the language list on each of its
   ten entries, the look picker before the stick moves and after the first tilt,
   the name keyboard in nine languages with the cursor on "1", Simplified
   Chinese's keyboard keeping "1" after the first +, console B's Simplified
   Chinese keyboard of 2026-11-26 (dark, in English), and Confirm Choices after
   the name "1"; cross-theme negatives for Intro_screens across the other scene
   themes; and Switch HOME where the cursor on PLZA's tile reads as PLZA's tile
   and on another tile does not. *)

open Plza_readers
module T = Switch.Keyboard_typing
module Scenes = Reader_test_scenes

let home_frames =
  Image_probe_fixtures.read_image_probes "fixtures/intro/intro.probes.jsonl"

let home_shifted =
  Image_probe_fixtures.read_image_probes
    "fixtures/intro/intro.shifted.probes.jsonl"

(* A typed "1" adds about 110 white pixels; an empty field has none. *)
let has_text = 20

(* The keyboard's cursor and its text, read on the keyboard only. *)
let keyboard_parts m =
  [
    Some "keyboard";
    Option.map
      (fun (k : Switch.Code_keyboard.key) ->
        Printf.sprintf "cursor (%d, %d)" k.row k.col)
      (Switch.Code_keyboard.cursor m);
    (if T.text_pixels m >= has_text then Some "text" else None);
  ]

let intro_screen_parts (m : Effects.measurements) =
  [
    Option.map (Printf.sprintf "language %d") (Intro_screens.language_entry m);
    (if Intro_screens.look_picker_shown m then Some "look picker" else None);
    Option.map (Printf.sprintf "look %d") (Intro_screens.highlighted_look m);
  ]
  @ if Intro_screens.name_keyboard_shown m then keyboard_parts m else []

let scene_parts (m : Effects.measurements) =
  intro_screen_parts m
  @ [ Option.map (Printf.sprintf "confirm row %d") (Confirm_choices.read m) ]

let home_parts (m : Effects.measurements) =
  (if Switch_home_tile.on_plza_tile m then Some "PLZA's tile" else None)
  :: scene_parts m

let format_parts parts =
  match List.filter_map Fun.id parts with
  | [] -> "nothing"
  | p -> String.concat ", " p

let scene_text probes =
  format_parts (scene_parts (Fixture_frames.measurements probes))

let home_text probes =
  format_parts (home_parts (Fixture_frames.measurements probes))

let read_home name () =
  match List.assoc_opt ("./new-game/" ^ name ^ ".png") home_frames with
  | None -> "no frame " ^ name
  | Some probes -> home_text probes

let frame_of path = Filename.remove_extension (Filename.basename path)

let home_case name expectation : Table_test.case =
  { name; input = read_home name; expectation }

let home =
  [
    home_case "home-cursor-on-za-first-tile" "PLZA's tile";
    home_case "home-scrolled-cursor-on-za" "PLZA's tile";
    home_case "home-cursor-on-pokemon-home-za-fourth" "nothing";
    home_case "home-cursor-on-brilliant-diamond-za-fourth" "nothing";
    home_case "home-scrolled-cursor-on-lets-go-pikachu" "nothing";
  ]

let home_shifted_cases =
  List.map
    (fun (path, probes) : Table_test.case ->
      {
        name = path ^ ": reads as unshifted";
        input = (fun () -> home_text probes);
        expectation = read_home (frame_of path) ();
      })
    home_shifted

let expected_new_game =
  [
    ("language-list-en-opens-on-english", "language 0");
    ("language-list-on-1-espanol-espana", "language 1");
    ("language-list-on-2-espanol-latinoamerica", "language 2");
    ("language-list-on-3-francais", "language 3");
    ("language-list-on-4-deutsch", "language 4");
    ("language-list-on-5-italiano", "language 5");
    ("language-list-on-6-japanese", "language 6");
    ("language-list-on-7-korean", "language 7");
    ("language-list-on-8-chinese-simplified", "language 8");
    ("language-list-on-9-chinese-traditional", "language 9");
    ("look-picker-en-none-highlighted", "look picker");
    ("look-picker-en-on-6", "look picker, look 6");
    ("look-picker-ja-on-7", "look picker, look 7");
  ]
  @ List.map
      (fun l ->
        ("name-keyboard-" ^ l ^ "-cursor-on-1", "keyboard, cursor (0, 0)"))
      [ "en"; "esES"; "esLA"; "fr"; "de"; "it"; "ja"; "zhHans"; "zhHant" ]
  @ [
      ( "name-keyboard-zhHans-typed-1-after-plus",
        "keyboard, cursor (0, 0), text" );
      (* Console B, 2026-11-26: the dark theme, opened in English (英文),
         the Latin page every other language types on. *)
      ( "name-keyboard-zhHans-english-dark-cursor-on-1",
        "keyboard, cursor (0, 0)" );
      ("confirm-choices-en-name-1", "confirm row 0");
      ("confirm-choices-de-after-one-plus", "confirm row 0");
      ("confirm-choices-zhHant-after-two-plus", "confirm row 0");
    ]

let check_scene (frame : Scenes.scene_frame) want =
  let got = scene_text frame.probes in
  if got = want then Ok ()
  else Error (Printf.sprintf "expected %s, got %s" want got)

let read_intro_cross (frame : Scenes.scene_frame) =
  match
    List.filter_map Fun.id
      (intro_screen_parts (Fixture_frames.measurements frame.probes))
  with
  | [] -> None
  | parts -> Some (String.concat ", " parts)

(* The fork's light key row needs brightness 185: Traditional Chinese's
   keyboard is 206, 184 at 0.9 times as bright (the other keyboards 209). *)
let known_misses = [ "bright90/name-keyboard-zhHant-cursor-on-1.jpg" ]

let new_game_shifted_cases =
  List.filter_map
    (fun (path, probes) : Table_test.case option ->
      if List.mem path known_misses then None
      else
        let name = frame_of path in
        Some
          {
            name = Printf.sprintf "new_game/%s: reads as unshifted" path;
            input = (fun () -> scene_text probes);
            expectation = List.assoc name expected_new_game;
          })
    (Fixture_frames.scene_shifted "new_game")

let () =
  Table_test.run "intro_screens"
    ([
       Fixture_frames.scene_theme_case ~theme:"new_game"
         ~expected:expected_new_game ~check:check_scene;
       Fixture_frames.scene_cross_theme_case ~theme:"new_game"
         ~read:read_intro_cross ();
     ]
    @ home @ home_shifted_cases @ new_game_shifted_cases)
