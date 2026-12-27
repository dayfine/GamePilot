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
  assert_that left as_long

let leaves_the_next_bend _ =
  assert_that (turned (without whole (bend () @ bend ()))) (near whole)

let leaves_one_to_the_other_side _ =
  let left = bend ~right:(-0.5) () in
  assert_that (turned (without 5. left)) (near (-.whole));
  assert_that (turned (without (-5.) left)) (near (5. -. whole));
  assert_that (turned (without 5. (left @ bend ()))) (near (-5.))

let more_than_there_is _ =
  let left = without (2. *. whole) (bend ()) in
  assert_that (turned left) (near 0.);
  assert_that left as_long

let () =
  run_test_tt_main
    ("camera_bends"
    >::: [
           "finishes the bend" >:: finishes_the_bend;
           "leaves the next bend" >:: leaves_the_next_bend;
           "leaves one to the other side" >:: leaves_one_to_the_other_side;
           "more than there is" >:: more_than_there_is;
         ])
