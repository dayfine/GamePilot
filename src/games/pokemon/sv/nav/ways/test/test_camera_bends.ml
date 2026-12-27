(* Sv_ways.Camera_bends: a bend the old sticks have begun is only finished by the
   next ones. *)
open OUnit2
open Matchers
module Bends = Sv_ways.Camera_bends

let motion = Sv_motion.Motion.on_foot

let move ?(right = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  let right_stick = (right, 0.) in
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let bend ?(right = 0.5) () = [ move 1_000; move ~right 300; move 2_000 ]
let turned = Bends.turned motion
let whole = turned (bend ())
let without deg moves = Bends.without motion ~deg moves
let near = float_equal ~epsilon:0.3
let as_long = field Sv_motion.Stick_moves.total_ms (equal_to 3_300)

let finishes_the_bend _ =
  let left = without (0.3 *. whole) (bend ()) in
  assert_that (turned left) (near (0.7 *. whole));
  assert_that left as_long;
  assert_that
    (List.map
       (fun (m : Sv_rules.Walk_args.stick_move) -> (m.right_stick, m.hold_ms))
       left)
    (equal_to
       [
         ((0., 0.), 1_000); ((0., 0.), 90); ((0.5, 0.), 210); ((0., 0.), 2_000);
       ])

(* A turn that has been made was made with its tilt. *)
let the_tilt_goes_with_its_bend_only _ =
  let pushed right_stick hold_ms = { (move hold_ms) with right_stick } in
  let tilt = pushed (0., -0.5) 400 in
  assert_that
    (without (0.3 *. whole) [ tilt; pushed (0.5, -0.4) 300 ])
    (equal_to [ tilt; move 90; pushed (0.5, -0.4) 210 ])

let leaves_the_next_bend _ =
  assert_that (turned (without whole (bend () @ bend ()))) (near whole)

let goes_on_in_the_next_bend _ =
  let left = without (1.4 *. whole) (bend () @ bend ()) in
  assert_that (turned left) (near (0.6 *. whole))

let the_left_stick_runs_the_same _ =
  let aside (m : Sv_rules.Walk_args.stick_move) =
    { m with x = 0.4; dash = true }
  in
  let moves = List.map aside (bend ()) in
  let runs (m : Sv_rules.Walk_args.stick_move) =
    (m.x, m.y, m.dash) = (0.4, 1., true)
  in
  let left = without (0.3 *. whole) moves in
  assert_that left (each (field runs (equal_to true)));
  assert_that (without 0. moves) (equal_to moves)

let leaves_one_to_the_other_side _ =
  let left = bend ~right:(-0.5) () in
  assert_that (turned (without 5. left)) (near (-.whole));
  assert_that (turned (without (-5.) left)) (near (5. -. whole));
  assert_that (turned (without 5. (left @ bend ()))) (near (-5.));
  assert_that
    (turned (without (0.3 *. whole) (bend () @ left)))
    (near (-0.3 *. whole))

let more_than_there_is _ =
  let left = without (2. *. whole) (bend ()) in
  assert_that (turned left) (near 0.);
  assert_that left as_long

let () =
  run_test_tt_main
    ("camera_bends"
    >::: [
           "finishes the bend" >:: finishes_the_bend;
           "the tilt goes with its bend only"
           >:: the_tilt_goes_with_its_bend_only;
           "leaves the next bend" >:: leaves_the_next_bend;
           "goes on in the next bend" >:: goes_on_in_the_next_bend;
           "the left stick runs the same" >:: the_left_stick_runs_the_same;
           "leaves one to the other side" >:: leaves_one_to_the_other_side;
           "more than there is" >:: more_than_there_is;
         ])
