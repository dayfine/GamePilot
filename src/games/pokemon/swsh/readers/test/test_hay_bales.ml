(* Hay_bales on frames of Turffield's Gym mission: images/wooloo/ (the Wooloo
   reader's frames, fixtures/hay_bales.probes.jsonl) and images/pens/ (run
   frames, fixtures/pens.probes.jsonl): the bales show beyond the mat, near and
   far, and not in the top strip only, after they fall, or on sunlit dirt. *)

open OUnit2
open Matchers
open Swsh_readers

let fixture name = Image_probe_fixtures.read_image_probes name

let in_view probes =
  List.map
    (fun (image, probes) ->
      (image, Hay_bales.in_view { seq = 0; t_ms = 0.; probes }))
    probes

let print l =
  String.concat "\n" (List.map (fun (i, b) -> Printf.sprintf "%s %b" i b) l)

let test_wooloo_frames _ =
  assert_that
    (in_view (fixture "fixtures/hay_bales.probes.jsonl"))
    (equal_to ~printer:print
       [
         ("flock-at-mat.jpg", true);
         ("flock-left-edge.jpg", true);
         ("flock-start.jpg", false);
         ("mat-16-board-far.jpg", true);
         ("mat-16-board-near.jpg", true);
         ("mat-16-zoomed.jpg", true);
         ("mat-close-board-cut.jpg", true);
         ("on-mat-bales-down.jpg", true);
         ("one-by-wall.jpg", false);
         ("south-wall-bucket.jpg", false);
         ("walk-through-1.jpg", false);
         ("walk-through-2.jpg", true);
         ("walk-through-3.jpg", true);
         ("walk-through-4.jpg", true);
       ])

let test_run_frames _ =
  assert_that
    (in_view (fixture "fixtures/pens.probes.jsonl"))
    (equal_to ~printer:print
       [
         ("bales-far.jpg", true);
         ("bales-near-mat.jpg", true);
         ("lane-bright-dirt.jpg", false);
         ("next-pen-dirt.jpg", false);
         ("pen-done-at-mat.jpg", false);
         ("pen-done-beside-mat.jpg", false);
         ("previous-mat-below.jpg", false);
         ("start-on-previous-mat.jpg", false);
       ])

let () =
  run_test_tt_main
    ("hay_bales"
    >::: [
           "Wooloo frames" >:: test_wooloo_frames;
           "run frames" >:: test_run_frames;
         ])
