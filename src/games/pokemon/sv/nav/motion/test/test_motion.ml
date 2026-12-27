(* Where sticks take the player (Sv_motion.Motion), on made-up sticks. On foot
   the wanted places follow this rule: the player runs 1 a second toward the left
   stick, 100 ms after it moves; the camera turns 88 degrees a second at a full
   right stick, at once, and the run bends with it. *)
open OUnit2
open Matchers
module Motion = Sv_motion.Motion

type pose = Sv_motion.Goal_walk.pose = { x : float; y : float; heading : float }
[@@deriving test_matcher, show]

let near = float_equal ~epsilon:2e-3
let at x y heading = match_pose ~x:(near x) ~y:(near y) ~heading:(near heading)
let start = { x = 0.; y = 0.; heading = 0. }

let sticks ?(turn = 0.) x y hold_ms : Sv_rules.Walk_args.stick_move =
  { x; y; right_stick = (turn, 0.); hold_ms; jump = false; dash = false }

let after = Motion.(pose_after on_foot)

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

(* A push of .3 leaves the player standing; one of .2 by the push does not. *)
let test_just_pushed_enough _ =
  assert_that
    (after ~before:(0., 0.) start [ sticks 0. 0.3 1000 ])
    (at 0. 0. 0.);
  assert_that
    (after ~before:(0., 0.) start [ sticks 0. 0.31 1000 ])
    (at 0. 0.9 0.);
  assert_that
    (Motion.(pose_after on_foot_by_push)
       ~before:(0., 0.) start
       [ sticks 0. 0.19 1000; sticks 0. 0.2 1000 ])
    (at 0. 0.2 0.)

let test_no_heading_over_180 _ =
  assert_that
    (after ~before:(0., 0.)
       { start with heading = 179. }
       [ sticks ~turn:1. 0. 0. 35 ])
    (at 0. 0. (-177.92))

let close = float_equal ~epsilon:1e-3

let test_turned _ =
  let turned from_ms until_ms =
    Motion.(turned on_foot)
      [
        sticks 0. 1. 1000;
        sticks ~turn:0.5 0. 1. 400;
        sticks ~turn:(-0.25) 0. 1. 1000;
      ]
      { from_ms; until_ms }
  in
  assert_that (turned 0. 1000.) (close 0.);
  assert_that (turned 0. 1400.) (close 17.6);
  assert_that (turned 1300. 1500.) (close 2.2);
  assert_that (turned 1400. 9000.) (close (-22.));
  assert_that (turned 1300. 1200.) (close 0.)

(* Half a push down for .4 s: 93.5 degrees a second times a factor of 1.5 with
   the camera level, 1.0 at 24 degrees down, .6 at 36 and .1 from 45. *)
let test_tilt_rate _ =
  let tilted tilt = 400. *. Motion.(tilt_rate on_foot) (-0.5) ~tilt in
  assert_that (tilted 0.) (close 28.05);
  assert_that (tilted (-40.)) (close 28.05);
  assert_that (tilted 24.) (close 18.7);
  assert_that (tilted 30.) (close 14.96);
  assert_that (tilted 60.) (close 1.87)

let pushes up hold_ms = { (sticks 0. 1. hold_ms) with right_stick = (0., up) }

(* The same push, the rate looked up anew each 20 ms, between the stops at -10
   and 43; one of .095 does nothing. *)
let test_tilted _ =
  let tilted ?(until_ms = 5000.) up hold_ms tilt =
    Motion.(tilted on_foot)
      [ sticks 0. 1. 1000; pushes up hold_ms ]
      { from_ms = 0.; until_ms } ~tilt
  in
  assert_that (tilted (-0.5) 400 0.) (close 25.1515);
  assert_that (tilted (-0.5) 400 24.) (close 14.0122);
  assert_that (tilted (-0.5) 400 30.) (close 10.766);
  assert_that (tilted ~until_ms:1000. (-0.5) 400 24.) (close 0.);
  assert_that (tilted 1. 3000 24.) (close (-34.));
  assert_that (tilted (-1.) 3000 24.) (close 19.);
  assert_that (tilted 0.095 3000 24.) (close 0.)

let test_the_places_on_the_way _ =
  let along for_ms =
    Motion.(along on_foot)
      ~before:(0., 1.) ~every_ms:500 ~for_ms start
      [ sticks 0. 1. 1200 ]
  in
  assert_that (along 6000)
    (elements_are [ at 0. 0. 0.; at 0. 0.5 0.; at 0. 1. 0. ]);
  assert_that (along 500) (elements_are [ at 0. 0. 0.; at 0. 0.5 0. ]);
  assert_that
    (Motion.(along on_foot)
       ~before:(0., 0.) ~every_ms:35 ~for_ms:40
       { start with heading = 179. }
       [ sticks ~turn:1. 0. 0. 1200 ])
    (elements_are [ at 0. 0. 179.; at 0. 0. (-177.92) ])

(* Recorded sticks run at once, and half pushed at half the pace. *)
let test_by_the_push _ =
  let ends motion =
    Motion.pose_after motion ~before:(0., 0.) start [ sticks 0. 0.5 1000 ]
  in
  assert_that (ends Motion.on_foot_by_push) (at 0. 0.5 0.);
  assert_that (ends Motion.on_foot) (at 0. 0.9 0.)

(* Along the camera first, then to its side; a quarter turn at 88 degrees a
   second is an arc of about 1.02 s, .651 across each way. *)
let test_the_line _ =
  let line = Motion.(line on_foot_by_push) ~before:(0., 0.) start in
  let ends_at along side = pair (near along) (near side) in
  let end_point moves = Sv_motion.Recorded_path.end_point (line moves) in
  assert_that
    (end_point [ sticks 0. 1. 1000; sticks 1. 0. 500 ])
    (ends_at 1. 0.5);
  assert_that (end_point [ sticks ~turn:1. 0. 1. 1023 ]) (ends_at 0.651 0.651);
  assert_that
    (Sv_motion.Recorded_path.length (line [ sticks 0. 0.1 500 ]))
    (close 1.);
  let from = { x = 2.; y = 1.; heading = 90. } in
  assert_that
    (Sv_motion.Recorded_path.end_point
       (Motion.(line on_foot) ~before:(0., 0.) from [ sticks 0. 1. 1100 ]))
    (ends_at 1. 3.);
  (* Who only stands has a line the way they look. *)
  let stood =
    Motion.(line on_foot) ~before:(0., 0.) from [ sticks 0. 0. 500 ]
  in
  let place = Sv_motion.Recorded_path.place stood (1., 2.) in
  assert_that (place.heading, place.across) (pair (close 90.) (close 0.))

let () =
  run_test_tt_main
    ("motion"
    >::: [
           "a run starts late" >:: test_a_run_starts_late;
           "a run ends late" >:: test_a_run_ends_late;
           "a turn bends the run" >:: test_a_turn_bends_the_run;
           "a side push" >:: test_a_side_push;
           "just pushed enough" >:: test_just_pushed_enough;
           "no heading over 180" >:: test_no_heading_over_180;
           "turned" >:: test_turned;
           "tilt rate" >:: test_tilt_rate;
           "tilted" >:: test_tilted;
           "on the way" >:: test_the_places_on_the_way;
           "by the push" >:: test_by_the_push;
           "the line" >:: test_the_line;
         ])
