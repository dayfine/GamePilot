(* Orthworm_in_sight on every Overworld scene frame (scenes/overworld, probed
   into fixtures/scenes.probes.jsonl) and its 9 colour shifts
   (fixtures/overworld.shifted.probes.jsonl): console A's 05.17-orthworm-chase
   run frames (640 wide: Scarlet's four night passes and sunlit ground with
   Orthworm, Violet's missed chases and sunlit sand without) plus the other
   Overworld theme frames (Area Zero overworld, starter/map-tutorial/settings).

   Headroom on the orthworm-chase frames, shifts included: Orthworm's largest
   blob is 0.0026 to 0.0049 of the frame (limit 0.001, 2.6 times under) and
   fills 0.35 or more of its box (limit 0.2); on the chase frames with no
   Orthworm no blob reaches the limit (the same ranges in OpenCV: none over
   0.00015 of the frame). Its centre stays in the middle of the screen, x 0.48
   to 0.56, y 0.28 to 0.40. *)

open OUnit2
open Matchers
open Sv_readers
module Scenes = Reader_test_scenes

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

type want = Orthworm | No_orthworm | Known_false_positive

let expected =
  [
    ("scarlet-end-1", Orthworm);
    ("scarlet-end-2", Orthworm);
    ("scarlet-end-3", Orthworm);
    ("scarlet-end-4", Orthworm);
    ("scarlet-sunlit-ground", Orthworm);
    ("violet-chase-field", No_orthworm);
    ("violet-missed-look", No_orthworm);
    ("violet-missed-rain-on-foot", No_orthworm);
    ("violet-missed-wall-riding", No_orthworm);
    ("violet-sunlit-sand", No_orthworm);
    ("alert-at-left-edge", No_orthworm);
    ("alert-burst-large", No_orthworm);
    ("alert-far-small", No_orthworm);
    ("alert-far-small-later", No_orthworm);
    ("alert-girafarig-right", No_orthworm);
    ("alert-girafarig-right-later", No_orthworm);
    ("alert-large-later", No_orthworm);
    ("alert-left", No_orthworm);
    (* Known steel-grey false positives on Area Zero's alert burst and battle
       flash (previously listed under alert-mark in cross-reader negatives). *)
    ("alert-run-burst-largest", Known_false_positive);
    ("alert-run-burst-on-cliff", Known_false_positive);
    ("bedroom", No_orthworm);
    ("bedroom-dressed", No_orthworm);
    ("none-black", No_orthworm);
    ("none-falling", No_orthworm);
    ("none-herd-calm", No_orthworm);
    ("none-overworld", No_orthworm);
    ("none-pack-arm-out", No_orthworm);
    ("none-pack-on-grass", No_orthworm);
    ("none-pack-on-rock", No_orthworm);
    ("none-question-mark-far", No_orthworm);
    ("none-question-mark-herd", No_orthworm);
    ("none-question-mark-left", No_orthworm);
    ("none-question-mark-low", No_orthworm);
    ("none-run-azumarill", No_orthworm);
    ("none-run-battle-flash", Known_false_positive);
    ("none-run-nemona", No_orthworm);
    ("none-run-pack-arm-up", No_orthworm);
    ("none-run-pack-at-edge", No_orthworm);
    ("none-run-pack-ledge", No_orthworm);
    ("none-stream", No_orthworm);
    ("overworld-after-swap", No_orthworm);
    ("overworld-battle-prompt", No_orthworm);
    ("overworld-mailbox", No_orthworm);
    ("overworld-path", No_orthworm);
    ("stairs-below", No_orthworm);
    ("stairs-climbing", No_orthworm);
    ("stairs-top", No_orthworm);
    ("stairs-walking", No_orthworm);
    ("upstairs-walking", No_orthworm);
  ]

(* Non-chase frames whose colours enter Orthworm's steel-grey range under
   extreme channel shifts. *)
let shifted_false_positives =
  [
    "bedroom";
    "none-run-nemona";
    "overworld-after-swap";
    "stairs-walking";
    "upstairs-walking";
  ]

let shifted = fixture "fixtures/overworld.shifted.probes.jsonl"
let shifts = 9

let in_middle =
  pair
    (is_between (module Float_ord) ~low:0.40 ~high:0.60)
    (is_between (module Float_ord) ~low:0.20 ~high:0.45)

let check_read ~want probes =
  let read = Orthworm_in_sight.read (measurements probes) in
  match (want, read) with
  | Orthworm, Some (x, y) ->
      if x >= 0.40 && x <= 0.60 && y >= 0.20 && y <= 0.45 then Ok ()
      else Error (Printf.sprintf "expected in middle, got (%.3f, %.3f)" x y)
  | Orthworm, None -> Error "expected Some in middle, got None"
  | No_orthworm, None -> Ok ()
  | No_orthworm, Some (x, y) ->
      Error (Printf.sprintf "expected None, got Some (%.3f, %.3f)" x y)
  | Known_false_positive, Some _ -> Ok ()
  | Known_false_positive, None ->
      Error "expected known false positive to read Some, got None"

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let overworld_theme _ =
  let frames = load_scenes () in
  let check (frame : Scenes.scene_frame) want = check_read ~want frame.probes in
  match Scenes.check_theme ~theme:"overworld" ~frames ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let assert_read path probes =
  let name = frame_name path in
  let read = Orthworm_in_sight.read (measurements probes) in
  match List.assoc name expected with
  | Orthworm -> assert_that read (is_some_and in_middle)
  | Known_false_positive -> ()
  | No_orthworm when List.mem name shifted_false_positives -> ()
  | No_orthworm -> assert_that read is_none

let case (path, probes) = path >:: fun _ -> assert_read path probes

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let missing_probe _ =
  assert_that (Orthworm_in_sight.shown (measurements [])) (equal_to false)

let () =
  run_test_tt_main
    ("SV Orthworm in sight"
    >::: [
           "overworld theme expectations" >:: overworld_theme;
           "every overworld frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no Orthworm" >:: missing_probe;
         ]
         @ List.map case shifted)
