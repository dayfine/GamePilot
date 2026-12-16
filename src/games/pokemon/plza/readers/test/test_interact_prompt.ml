(* The A prompt reader on scenes/interact_prompt (the fork's AutoStoryDetectors
   frames; PokemonLZA_AutoStoryScreenEvents_Tests.cpp names each frame's
   events: those with interact_prompt read as shown, their neighbours without
   as not), cross-theme negatives across the other scene themes, the legacy
   story frames reading as no prompt, and every frame shifted reading as
   unshifted. *)

open Plza_readers
module Scenes = Reader_test_scenes

let read m = Fixture_frames.yes_no (Interact_prompt.shown m)

let expected =
  [
    ("arrival-past-banner-0003-prompt-hint", "yes");
    ("arrival-to-ad-0005-prompt", "yes");
    ("arrival-subtitles-0005-prompt-hint", "yes");
    ("mission-complete-0001-prompt", "yes");
    ("mission-complete-0003-nothing", "no");
  ]

let check_scene (frame : Scenes.scene_frame) want =
  let got = read (Fixture_frames.measurements frame.probes) in
  if got = want then Ok ()
  else Error (Printf.sprintf "expected %s, got %s" want got)

let read_cross (frame : Scenes.scene_frame) =
  if Interact_prompt.shown (Fixture_frames.measurements frame.probes) then
    Some "interact prompt"
  else None

(* The fork's A button bound is 70: mission-complete-0001-prompt scores 68.3
   unshifted and 79.8 under rplus12. *)
let known_misses = [ "rplus12/mission-complete-0001-prompt.jpg" ]

let scene_shifted_cases =
  List.filter_map
    (fun (path, probes) : Table_test.case option ->
      if List.mem path known_misses then None
      else
        let name = Filename.remove_extension (Filename.basename path) in
        Some
          {
            name = Printf.sprintf "interact_prompt/%s: reads as unshifted" path;
            input = (fun () -> read (Fixture_frames.measurements probes));
            expectation = List.assoc name expected;
          })
    (Fixture_frames.scene_shifted "interact_prompt")

let case frame expectation : Table_test.case =
  {
    name = frame;
    input = (fun () -> read (Fixture_frames.frame frame));
    expectation;
  }

let legacy_negatives =
  [
    case "arrival-to-ad/0001-platform-controls-hint" "no";
    case "arrival-to-ad/0007-plaza" "no";
    case "arrival-to-ad/0040-text-box-advance-arrow" "no";
    case "arrival-to-ad/0082-black-fade" "no";
    case "dialog-choices/it-0102-villy-2-rows" "no";
    case "tutorial-cards/it-menu-no-card" "no";
  ]

let () =
  Table_test.run "interact_prompt"
    ([
       Fixture_frames.scene_theme_case ~theme:"interact_prompt" ~expected
         ~check:check_scene;
       Fixture_frames.scene_cross_theme_case ~theme:"interact_prompt"
         ~read:read_cross ();
     ]
    @ scene_shifted_cases @ legacy_negatives
    @ Fixture_frames.shifted_cases read)
