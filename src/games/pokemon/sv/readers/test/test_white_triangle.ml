(* White_triangle on made-up frames (draw_white_triangle_frames.py; no capture
   of the Levincia gym's hide-and-seek has been read here yet): the template
   laid in the box over a dark scene and over a sky shows; the scene alone and
   a filled white square of the triangle's size do not. Each frame with its
   colours shifted as another capture card might show it
   (fixtures/white-triangle.shifted.probes.jsonl, regen_fixture.sh) reads the
   same.

   Headroom on these frames, shifts included: the triangle scores 3.9 to 7.8
   (limit 50), its fill is 0.94 to 0.98 of the template's (bounds 0.8 to 1.4)
   and its aspect 1.0 to 1.07 of the template's (bounds 0.8 to 1.2); the
   square's fill is 1.71 of the template's. A real frame will score higher
   than a pasted template: measure it before trusting the margin.

   Also the watcher's 250 ms hold, on frames made up from those reads. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)

let measurements ?(t_ms = 0.) probes : Effects.measurements =
  { seq = 1; t_ms; probes }

let expected =
  [
    ("triangle-dark", true);
    ("triangle-sky", true);
    ("no-triangle", false);
    ("white-square", false);
  ]

let frames = fixture "fixtures/white-triangle.probes.jsonl"

let probes_of name =
  match List.find_opt (fun (p, _) -> frame_name p = name) frames with
  | Some (_, probes) -> probes
  | None -> assert_failure ("no frame " ^ name)

let frame_case (name, shows) =
  name >:: fun _ ->
  assert_that
    (White_triangle.shown (measurements (probes_of name)))
    (equal_to ~printer:string_of_bool shows)

let every_frame_expected _ =
  assert_that (List.length frames)
    (equal_to ~printer:string_of_int (List.length expected))

let shifted_cases =
  List.map
    (fun (path, probes) ->
      path >:: fun _ ->
      let shows = List.assoc (frame_name path) expected in
      assert_that
        (White_triangle.shown (measurements probes))
        (equal_to ~printer:string_of_bool shows))
    (fixture "fixtures/white-triangle.shifted.probes.jsonl")

let shifted_every_frame _ =
  assert_that
    (List.length (fixture "fixtures/white-triangle.shifted.probes.jsonl"))
    (equal_to ~printer:string_of_int (9 * List.length expected))

let missing_probe _ =
  assert_that (White_triangle.shown (measurements [])) (equal_to false)

(* The watcher over [names] at [step_ms] apart: whether it held at each. *)
let watched ~step_ms names =
  let watch = White_triangle.watcher () in
  List.mapi
    (fun i name ->
      watch (measurements ~t_ms:(float_of_int i *. step_ms) (probes_of name)))
    names

let bools =
  equal_to ~printer:(fun l -> String.concat " " (List.map string_of_bool l))

let holds_after_250_ms _ =
  assert_that
    (watched ~step_ms:100.
       [ "triangle-dark"; "triangle-dark"; "triangle-dark"; "triangle-dark" ])
    (bools [ false; false; false; true ])

let a_gap_restarts_the_hold _ =
  assert_that
    (watched ~step_ms:100.
       [
         "triangle-dark";
         "triangle-dark";
         "no-triangle";
         "triangle-dark";
         "triangle-dark";
         "triangle-dark";
         "triangle-dark";
       ])
    (bools [ false; false; false; false; false; false; true ])

let probes_one _ =
  let picture : Wire.box = { x = 0.; y = 0.; w = 1.; h = 1. } in
  assert_that
    (List.length (White_triangle.probes ~picture ~template:"t"))
    (equal_to ~printer:string_of_int 1)

let () =
  run_test_tt_main
    ("White_triangle"
    >::: [
           "every frame has an expectation" >:: every_frame_expected;
           "every shifted frame is there" >:: shifted_every_frame;
           "a missing probe shows nothing" >:: missing_probe;
           "held 250 ms" >:: holds_after_250_ms;
           "a gap restarts the hold" >:: a_gap_restarts_the_hold;
           "one probe" >:: probes_one;
         ]
         @ List.map frame_case expected
         @ shifted_cases)
