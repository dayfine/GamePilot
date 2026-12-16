(* The Confirm Choices reader on scenes/confirm_choices
   (PokemonLZA_IntroScreens_Tests.cpp: AutoStoryConfirmChoices/<language>_<row>
   reads as its row), cross-theme negatives across the other scene themes, the
   legacy story frames reading as no such screen, and every frame shifted
   reading as unshifted. *)

open Plza_readers
module Scenes = Reader_test_scenes

let row m =
  match Confirm_choices.read m with Some r -> string_of_int r | None -> "none"

let expected =
  [
    ("English_0", "0");
    ("English_1", "1");
    ("English_2", "2");
    ("German_2", "2");
    ("Japanese_1", "1");
  ]

let check_scene (frame : Scenes.scene_frame) want =
  let got = row (Fixture_frames.measurements frame.probes) in
  if got = want then Ok ()
  else Error (Printf.sprintf "expected %s, got %s" want got)

let cross_allowlist : Scenes.allow_entry list =
  [
    {
      theme = "new_game";
      name = "confirm-choices-en-name-1";
      reason = "New game ends on the Confirm Choices screen";
    };
    {
      theme = "new_game";
      name = "confirm-choices-de-after-one-plus";
      reason = "New game ends on the Confirm Choices screen";
    };
    {
      theme = "new_game";
      name = "confirm-choices-zhHant-after-two-plus";
      reason = "New game ends on the Confirm Choices screen";
    };
  ]

let read_cross (frame : Scenes.scene_frame) =
  Option.map
    (Printf.sprintf "confirm row %d")
    (Confirm_choices.read (Fixture_frames.measurements frame.probes))

let scene_shifted_cases =
  List.map
    (fun (path, probes) : Table_test.case ->
      let name = Filename.remove_extension (Filename.basename path) in
      {
        name = Printf.sprintf "confirm_choices/%s: reads as unshifted" path;
        input = (fun () -> row (Fixture_frames.measurements probes));
        expectation = List.assoc name expected;
      })
    (Fixture_frames.scene_shifted "confirm_choices")

let case frame expectation : Table_test.case =
  {
    name = frame;
    input = (fun () -> row (Fixture_frames.frame frame));
    expectation;
  }

let legacy_negatives =
  [
    case "arrival-to-ad/0001-platform-controls-hint" "none";
    case "arrival-to-ad/0065-text-box-choice-box" "none";
    case "arrival-to-ad/0082-black-fade" "none";
    case "dialog-choices/it-0102-villy-2-rows" "none";
    case "tutorial-cards/it-menu-no-card" "none";
  ]

let () =
  Table_test.run "confirm_choices"
    ([
       Fixture_frames.scene_theme_case ~theme:"confirm_choices" ~expected
         ~check:check_scene;
       Fixture_frames.scene_cross_theme_case ~theme:"confirm_choices"
         ~allowlist:cross_allowlist ~read:read_cross ();
     ]
    @ scene_shifted_cases @ legacy_negatives
    @ Fixture_frames.shifted_cases row)
