(* Wooloo_mat on the frames of Turffield's Gym mission (scenes/wooloo and
   scenes/pens, probed into fixtures/scenes.probes.jsonl). The mat shows on the
   frames near it and nowhere else, and the wool level with or beyond it (a
   landed flock, the count board) is not in the pen. *)

open OUnit2
open Swsh_readers
module Scenes = Reader_test_scenes

let load_scenes () =
  match Scenes.load_scenes "fixtures/scenes.probes.jsonl" with
  | Ok frames -> frames
  | Error msg -> assert_failure msg

let scenes = load_scenes ()
let measurements probes : Effects.measurements = { seq = 0; t_ms = 0.; probes }

let run_theme ~theme expected check =
  match Scenes.check_theme ~theme ~frames:scenes ~expected ~check with
  | Ok () -> ()
  | Error errs ->
      assert_failure
        (String.concat "\n" (List.map Scenes.format_theme_error errs))

(* Frames with the mat in view, plus wool in the pen and wool at the mat: the
   landed flock and the board's picture are at the mat; up close the board's
   lower parts, below the mat's edge, still read as wool in the pen (the herd's
   blacklist ignores them, since they never move). *)
let wooloo_expected =
  [
    ("flock-at-mat", (true, (1, 0)));
    ("flock-left-edge", (true, (2, 1)));
    ("flock-start", (false, (12, 0)));
    ("mat-16-board-far", (true, (0, 2)));
    ("mat-16-board-near", (true, (2, 1)));
    ("mat-16-zoomed", (true, (0, 2)));
    ("mat-close-board-cut", (true, (0, 0)));
    ("on-mat-bales-down", (true, (0, 0)));
    ("one-by-wall", (false, (2, 0)));
    ("south-wall-bucket", (false, (0, 0)));
    ("walk-through-1", (false, (10, 0)));
    ("walk-through-2", (true, (9, 0)));
    ("walk-through-3", (true, (8, 1)));
    ("walk-through-4", (true, (4, 1)));
  ]

let test_wooloo_theme _ =
  run_theme ~theme:"wooloo" wooloo_expected
    (fun (frame : Scenes.scene_frame) (want_mat, (want_pen, want_at_mat)) ->
      let m = measurements frame.probes in
      let mats = Wooloo_mat.read m in
      let got_mat = mats <> [] in
      let at_mat, in_pen =
        List.partition (Wooloo_mat.beyond mats) (Wooloo_flock.wool m)
      in
      let got = (got_mat, (List.length in_pen, List.length at_mat)) in
      if got = (want_mat, (want_pen, want_at_mat)) then Ok ()
      else
        Error
          (Printf.sprintf "expected (%b, (%d, %d)), got (%b, (%d, %d))" want_mat
             want_pen want_at_mat got_mat (List.length in_pen)
             (List.length at_mat)))

(* Run frames of the herd (scenes/pens), seen from the player's row: the wool in
   the pen and at the pen's own mat (north of the player), whether the last
   pen's mat is south of the player (the pen's south edge), and whether a mat is
   beside or ahead of the player, near enough that its bales would show. On the
   last pen's mat at the start, the wool ahead is this pen's. *)
let usual_player_y = 575.

let pens_expected =
  [
    ("bales-far-from-west-wall", ((0, 1), false, false));
    ("bales-far", ((1, 3), false, false));
    ("bales-in-top-strip", ((3, 0), false, false));
    ("bales-near-mat", ((1, 2), false, true));
    ("cutscene-arrow-board", ((1, 0), false, true));
    ("cutscene-bales-low-angle", ((0, 3), false, true));
    ("cutscene-bales-over-mat", ((1, 0), false, true));
    ("lane-bright-dirt", ((0, 0), false, false));
    ("next-pen-dirt", ((2, 0), false, false));
    ("pen-done-at-mat", ((1, 4), false, true));
    ("pen-done-beside-mat", ((4, 0), false, true));
    ("previous-mat-below", ((0, 0), true, false));
    ("start-on-previous-mat", ((4, 0), false, true));
    ("walking-north-near-mat", ((1, 0), false, false));
    ("walking-north-to-mat", ((1, 1), false, false));
  ]

let test_from_the_player _ =
  run_theme ~theme:"pens" pens_expected
    (fun (frame : Scenes.scene_frame) ((wa, wb), ws, wn) ->
      let m = measurements frame.probes in
      let player_y =
        Option.fold ~none:usual_player_y ~some:snd (Wooloo_flock.player m)
      in
      let mats = Wooloo_mat.read m in
      let at_mat, in_pen =
        List.partition
          (Wooloo_mat.beyond (Wooloo_mat.north_of ~player_y mats))
          (Wooloo_flock.wool m)
      in
      let got =
        ( (List.length in_pen, List.length at_mat),
          Wooloo_mat.south_of ~player_y mats <> [],
          Wooloo_mat.beside_or_ahead ~player_y mats )
      in
      if got = ((wa, wb), ws, wn) then Ok ()
      else
        let (ga, gb), gs, gn = got in
        Error
          (Printf.sprintf "expected ((%d, %d), %b, %b), got ((%d, %d), %b, %b)"
             wa wb ws wn ga gb gs gn))

let () =
  run_test_tt_main
    ("wooloo_mat"
    >::: [
           "wooloo theme expectations" >:: test_wooloo_theme;
           "pens theme expectations" >:: test_from_the_player;
         ])
