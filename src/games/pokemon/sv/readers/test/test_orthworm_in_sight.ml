(* Orthworm_in_sight on console A's 05.17-orthworm-chase run frames
   (images/orthworm, 640 wide): the last frame of Scarlet's four passes of
   2026-12-08, Orthworm on the ground north of hole 2 at night; Scarlet's
   first frame of 05.18 of 2026-12-09, Orthworm on the ground in sunlight;
   Violet's missed chases of 2026-12-09 in the rain: the last frame on foot
   facing an empty field, the last frame riding into a wall, one frame of the
   look and one of the dash over the field; and Violet after the missed
   chase, sunlit sand and rock with no Orthworm (2026-12-09, the frame that
   red-only ranges took for it). Each frame with its colours shifted as
   another capture card might show it (fixtures/orthworm.shifted.probes.jsonl,
   regen_fixture.sh) reads the same.

   Headroom, shifts included: Orthworm's largest blob is 0.0026 to 0.0049 of
   the frame (limit 0.001, 2.6 times under) and fills 0.35 or more of its box
   (limit 0.2); on the frames with no Orthworm no blob reaches the limit (the
   same ranges in OpenCV: none over 0.00015 of the frame). Its centre stays in
   the middle of the screen, x 0.48 to 0.56, y 0.28 to 0.40. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)
let measurements probes : Effects.measurements = { seq = 1; t_ms = 0.; probes }

let expected =
  [
    ("scarlet-end-1", true);
    ("scarlet-end-2", true);
    ("scarlet-end-3", true);
    ("scarlet-end-4", true);
    ("scarlet-sunlit-ground", true);
    ("violet-chase-field", false);
    ("violet-missed-look", false);
    ("violet-missed-rain-on-foot", false);
    ("violet-missed-wall-riding", false);
    ("violet-sunlit-sand", false);
  ]

let frames = fixture "fixtures/orthworm.probes.jsonl"
let shifted = fixture "fixtures/orthworm.shifted.probes.jsonl"
let shifts = 9
let in_middle (x, y) = x > 0.40 && x < 0.60 && y > 0.20 && y < 0.45

let assert_read path probes =
  let shows = List.assoc (frame_name path) expected in
  let read = Orthworm_in_sight.read (measurements probes) in
  assert_that (Option.is_some read) (equal_to ~printer:string_of_bool shows);
  Option.iter
    (fun ((x, y) as c) ->
      assert_bool (Printf.sprintf "Orthworm at (%.2f, %.2f)" x y) (in_middle c))
    read

let case (path, probes) = path >:: fun _ -> assert_read path probes

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let every_frame_shifted _ =
  assert_that (List.length shifted)
    (equal_to ~printer:string_of_int (shifts * List.length expected))

let missing_probe _ =
  assert_that (Orthworm_in_sight.shown (measurements [])) (equal_to false)

let () =
  run_test_tt_main
    ("SV Orthworm in sight"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every frame shifted 9 ways" >:: every_frame_shifted;
           "no probe, no Orthworm" >:: missing_probe;
         ]
         @ List.map case frames @ List.map case shifted)
