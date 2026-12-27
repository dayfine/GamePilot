(* Places around someone on the plane (Sv_motion.Plane_frame). *)
open OUnit2
open Matchers
module Frame = Sv_motion.Plane_frame

let is_at (a, b) =
  let near = float_equal ~epsilon:1e-9 in
  pair (near a) (near b)

(* Someone 1 along and 2 across: what is 4 ahead of them and 3 to the right, for
   each way they may look. *)
let cases =
  [
    ("ahead of the plane", 0., (5., 5.));
    ("to its right", 90., (-2., 6.));
    ("back", 180., (-3., -1.));
    ("to its left", -90., (4., -2.));
    ("between", 36.8698976458440, (2.4, 6.8));
  ]

let case (name, heading, place) =
  name >:: fun _ ->
  let frame : Frame.t = { at = (1., 2.); heading } in
  assert_that (Frame.placed frame (4., 3.)) (is_at place);
  assert_that (Frame.seen_from frame place) (is_at (4., 3.))

(* A pose's y runs along the plane and its x across. *)
let a_pose _ =
  let frame = Frame.of_pose { x = 2.; y = 1.; heading = 90. } in
  assert_that (Frame.placed frame (4., 3.)) (is_at (-2., 6.))

let () =
  run_test_tt_main
    ("plane frame" >::: ("a pose" >:: a_pose) :: List.map case cases)
