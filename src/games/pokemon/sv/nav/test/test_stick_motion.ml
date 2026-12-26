(* Where sticks take the player (Sv_nav.Stick_motion), on made-up sticks. The
   wanted places follow this rule: the player runs 1 a second toward the left
   stick, 100 ms after it moves; the camera turns 88 degrees a second at a full
   right stick, at once, and the run bends with it. *)
open OUnit2
open Matchers

type pose = Sv_nav.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:2e-3
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)
let start = { x = 0.; y = 0.; heading = 0. }

let sticks ?(turn = 0.) x y hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = (turn, 0.); hold_ms; jump = false; dash = false }

let after = Sv_nav.Stick_motion.after

let test_a_run_starts_late _ =
  assert_that
    (after ~before:(0., 0.)
       { x = 1.; y = 2.; heading = 90. }
       [ sticks 0. 1. 2000 ])
    (at 2.9 2. 90.)

let test_a_run_ends_late _ =
  assert_that
    (after ~before:(0., 1.) start [ sticks 0. 1. 1000; sticks 0. 0.2 1000 ])
    (at 0. 1.1 0.)

let test_a_turn_bends_the_run _ =
  assert_that
    (after ~before:(0., 1.) start
       [ sticks ~turn:0.35 0. 1. 1000; sticks 0. 1. 1000 ])
    (at 0.7757 1.8111 30.8)

let test_a_side_push _ =
  assert_that (after ~before:(1., 0.) start [ sticks 1. 0. 1000 ]) (at 1. 0. 0.);
  assert_that
    (after ~before:(0., 1.) start [ sticks 0.1 1. 1000 ])
    (at 0. 1. 0.)

let test_the_places_on_the_way _ =
  let along for_ms =
    Sv_nav.Stick_motion.along ~before:(0., 1.) ~every_ms:500 ~for_ms start
      [ sticks 0. 1. 1200 ]
  in
  assert_that (along 6000)
    (elements_are [ at 0. 0. 0.; at 0. 0.5 0.; at 0. 1. 0. ]);
  assert_that (along 500) (elements_are [ at 0. 0. 0.; at 0. 0.5 0. ]);
  (* Every 35 ms, and no heading over 180. *)
  assert_that
    (Sv_nav.Stick_motion.along ~before:(0., 0.) ~every_ms:33 ~for_ms:40
       { start with heading = 179. }
       [ sticks ~turn:1. 0. 0. 1200 ])
    (elements_are [ at 0. 0. 179.; at 0. 0. (-177.92) ])

let () =
  run_test_tt_main
    ("stick_motion"
    >::: [
           "a run starts late" >:: test_a_run_starts_late;
           "a run ends late" >:: test_a_run_ends_late;
           "a turn bends the run" >:: test_a_turn_bends_the_run;
           "a side push" >:: test_a_side_push;
           "on the way" >:: test_the_places_on_the_way;
         ])
