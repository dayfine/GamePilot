(* White_triangle on console A's Violet frames at the Levincia gym
   (images/white-triangle, 2026-12-07): Clavell's hide-and-seek portrait shows
   the triangle; Iono's stream logo and dialog, Clavell's dialog, the loading
   black, the street and the two GYM TEST cards do not. Each frame with its
   colours shifted as another capture card might show it
   (fixtures/white-triangle.shifted.probes.jsonl, regen_fixture.sh) reads the
   same.

   Headroom, shifts included: the triangle scores 9.9 to 36.5 (limit 50), its
   fill is 0.89 to 0.99 of the template's (bounds 0.8 to 1.4) and its aspect
   0.94 to 1.07 (bounds 0.8 to 1.2). No negative gives a blob at all: nothing
   in the box is 190 bright on every channel. The console's five portrait
   frames are the same pixels in the box, so one is kept.

   Also a white square of the triangle's size (fill 1.71 of the template's) and
   the watcher's 250 ms hold, on frames made up from those reads. *)

open OUnit2
open Matchers
open Sv_readers

let fixture path = Image_probe_fixtures.read_image_probes path
let frame_name path = Filename.remove_extension (Filename.basename path)

let measurements ?(t_ms = 0.) probes : Effects.measurements =
  { seq = 1; t_ms; probes }

let expected =
  [
    ("clavell-portrait", true);
    ("clavell-dialog", false);
    ("gym-test-card", false);
    ("gym-test-find-walksabout", false);
    ("iono-dialog", false);
    ("iono-stream-logo", false);
    ("levincia-street", false);
    ("loading-black", false);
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

let white_square _ =
  let square : Wire.Blob_find.blob =
    {
      filter = 0;
      x = 1824.;
      y = 38.;
      w = 15.;
      h = 16.;
      fill = 1.0;
      stray = None;
      score = Some 10.;
      overlap = None;
      ground = None;
    }
  in
  assert_that
    (White_triangle.shown
       (measurements
          [ ("sv.white_triangle", Wire.Find { blobs = [ square ] }) ]))
    (equal_to false)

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
       [
         "clavell-portrait";
         "clavell-portrait";
         "clavell-portrait";
         "clavell-portrait";
       ])
    (bools [ false; false; false; true ])

let a_gap_restarts_the_hold _ =
  assert_that
    (watched ~step_ms:100.
       [
         "clavell-portrait";
         "clavell-portrait";
         "levincia-street";
         "clavell-portrait";
         "clavell-portrait";
         "clavell-portrait";
         "clavell-portrait";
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
           "a white square is not the triangle" >:: white_square;
           "held 250 ms" >:: holds_after_250_ms;
           "a gap restarts the hold" >:: a_gap_restarts_the_hold;
           "one probe" >:: probes_one;
         ]
         @ List.map frame_case expected
         @ shifted_cases)
