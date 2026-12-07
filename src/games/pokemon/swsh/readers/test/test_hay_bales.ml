(* Hay_bales on frames of Turffield's Gym mission: images/wooloo/ (the Wooloo
   reader's frames: fixtures/hay_bales.probes.jsonl with the Wooloo reader's
   fixtures/wooloo.probes.jsonl) and images/pens/ (run frames,
   fixtures/pens.probes.jsonl). Per frame: the bales below the top strip, near
   and far; in the strip, seen from the pen's south half; and the cutscene of
   their fall, close up with no player, which play near the mat (the player in
   view) and far bales with no player found are not. Sunlit dirt and the pen
   after the fall show none. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name = Image_probe_fixtures.read_image_probes name
let wool = fixture "fixtures/wooloo.probes.jsonl"

let with_wool (image, probes) =
  (image, probes @ Option.value ~default:[] (List.assoc_opt image wool))

let reads (image, probes) =
  let m : Effects.measurements = { seq = 0; t_ms = 0.; probes } in
  (image, (Hay_bales.in_view m, Hay_bales.far_in_view m, Hay_bales.falling m))

let print l =
  String.concat "\n"
    (List.map
       (fun (i, (a, b, c)) -> Printf.sprintf "(%S, (%b, %b, %b));" i a b c)
       l)

let test_wooloo_frames _ =
  assert_that
    (List.map reads
       (List.map with_wool (fixture "fixtures/hay_bales.probes.jsonl")))
    (equal_to ~printer:print
       [
         ("flock-at-mat.jpg", (true, false, false));
         ("flock-left-edge.jpg", (true, false, false));
         ("flock-start.jpg", (false, true, false));
         ("mat-16-board-far.jpg", (true, false, false));
         ("mat-16-board-near.jpg", (true, true, false));
         ("mat-16-zoomed.jpg", (true, true, false));
         ("mat-close-board-cut.jpg", (true, false, false));
         ("on-mat-bales-down.jpg", (true, true, false));
         ("one-by-wall.jpg", (false, true, false));
         ("south-wall-bucket.jpg", (false, false, false));
         ("walk-through-1.jpg", (false, true, false));
         ("walk-through-2.jpg", (true, true, false));
         ("walk-through-3.jpg", (true, true, false));
         ("walk-through-4.jpg", (true, true, false));
       ])

let test_run_frames _ =
  assert_that
    (List.map reads (fixture "fixtures/pens.probes.jsonl"))
    (equal_to ~printer:print
       [
         ("bales-far-from-west-wall.jpg", (true, false, false));
         ("bales-far.jpg", (true, true, false));
         ("bales-in-top-strip.jpg", (false, true, false));
         ("bales-near-mat.jpg", (true, false, false));
         ("cutscene-arrow-board.jpg", (true, false, true));
         ("cutscene-bales-low-angle.jpg", (true, false, true));
         ("cutscene-bales-over-mat.jpg", (true, false, true));
         ("lane-bright-dirt.jpg", (false, false, false));
         ("next-pen-dirt.jpg", (false, false, false));
         ("pen-done-at-mat.jpg", (false, false, false));
         ("pen-done-beside-mat.jpg", (false, false, false));
         ("previous-mat-below.jpg", (false, false, false));
         ("start-on-previous-mat.jpg", (false, false, false));
         ("walking-north-near-mat.jpg", (true, false, false));
         ("walking-north-to-mat.jpg", (true, true, false));
       ])

let () =
  run_test_tt_main
    ("hay_bales"
    >::: [
           "Wooloo frames" >:: test_wooloo_frames;
           "run frames" >:: test_run_frames;
         ])
