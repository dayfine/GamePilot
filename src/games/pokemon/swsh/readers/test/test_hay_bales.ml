(* Hay_bales on frames of Turffield's Gym mission (scenes/wooloo and
   scenes/pens, probed into fixtures/scenes.probes.jsonl). Per frame: the bales
   below the top strip, near and far; in the strip, seen from the pen's south
   half; and the cutscene of their fall, close up with no player, which play
   near the mat (the player in view) and far bales with no player found are not.
   Sunlit dirt and the pen after the fall show none. *)

open OUnit2
open Swsh_readers
module Scenes = Reader_test_scenes

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()

let check_bales (frame : Scenes.scene_frame) (wa, wb, wc) =
  let m : Effects.measurements =
    { seq = 0; t_ms = 0.; probes = frame.probes }
  in
  let ga, gb, gc =
    (Hay_bales.in_view m, Hay_bales.far_in_view m, Hay_bales.falling m)
  in
  if (ga, gb, gc) = (wa, wb, wc) then Ok ()
  else
    Error
      (Printf.sprintf "expected (%b, %b, %b), got (%b, %b, %b)" wa wb wc ga gb
         gc)

let run_theme ~theme expected =
  match
    Scenes.check_theme ~theme ~frames:scenes ~expected ~check:check_bales
  with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

let test_wooloo_frames _ =
  run_theme ~theme:"wooloo"
    [
      ("flock-at-mat", (true, false, false));
      ("flock-left-edge", (true, false, false));
      ("flock-start", (false, true, false));
      ("mat-16-board-far", (true, false, false));
      ("mat-16-board-near", (true, true, false));
      ("mat-16-zoomed", (true, true, false));
      ("mat-close-board-cut", (true, false, false));
      ("on-mat-bales-down", (true, true, false));
      ("one-by-wall", (false, true, false));
      ("south-wall-bucket", (false, false, false));
      ("walk-through-1", (false, true, false));
      ("walk-through-2", (true, true, false));
      ("walk-through-3", (true, true, false));
      ("walk-through-4", (true, true, false));
    ]

let test_run_frames _ =
  run_theme ~theme:"pens"
    [
      ("bales-far-from-west-wall", (true, false, false));
      ("bales-far", (true, true, false));
      ("bales-in-top-strip", (false, true, false));
      ("bales-near-mat", (true, false, false));
      ("cutscene-arrow-board", (true, false, true));
      ("cutscene-bales-low-angle", (true, false, true));
      ("cutscene-bales-over-mat", (true, false, true));
      ("lane-bright-dirt", (false, false, false));
      ("next-pen-dirt", (false, false, false));
      ("pen-done-at-mat", (false, false, false));
      ("pen-done-beside-mat", (false, false, false));
      ("previous-mat-below", (false, false, false));
      ("start-on-previous-mat", (false, false, false));
      ("walking-north-near-mat", (true, false, false));
      ("walking-north-to-mat", (true, true, false));
    ]

let () =
  run_test_tt_main
    ("hay_bales"
    >::: [
           "Wooloo frames" >:: test_wooloo_frames;
           "run frames" >:: test_run_frames;
         ])
