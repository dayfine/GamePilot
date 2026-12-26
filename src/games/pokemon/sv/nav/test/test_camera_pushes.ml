(* What right-stick pushes do to the camera (Sv_nav.Camera_pushes), on made-up
   sticks. The wanted figures follow this rule: 88 degrees a second to the side
   at a full push; up and down 93.5 times a factor of 1.5 with the camera level,
   1.0 at 24 degrees down and 0.6 at 36; nothing for a push of .095 or less in
   all. *)
open OUnit2
open Matchers
module Pushes = Sv_nav.Camera_pushes

let near = float_equal ~epsilon:1e-3

let sticks right_stick hold_ms : Sv_rules.Walk_args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let moves =
  [ sticks (0., 0.) 1000; sticks (0.5, -0.5) 400; sticks (-0.25, 0.) 1000 ]

let span from_ms until_ms = { Pushes.from_ms; until_ms }

let test_turned _ =
  let turned = Pushes.turned moves in
  assert_that (turned (span 0. 1000.)) (near 0.);
  assert_that (turned (span 0. 1400.)) (near 17.6);
  assert_that (turned (span 1300. 1500.)) (near 2.2);
  assert_that (turned (span 1400. 9000.)) (near (-22.));
  assert_that (turned (span 1300. 1200.)) (near 0.)

let test_tilted _ =
  let tilted tilt = Pushes.tilted moves (span 0. 5000.) ~tilt in
  assert_that (tilted 0.) (near 28.05);
  assert_that (tilted (-40.)) (near 28.05);
  assert_that (tilted 24.) (near 18.7);
  assert_that (tilted 30.) (near 14.96);
  assert_that (tilted 60.) (near 1.87)

let test_a_weak_push_does_nothing _ =
  let turned push = Pushes.turned [ sticks push 1000 ] (span 0. 1000.) in
  assert_that (turned (0.095, 0.)) (near 0.);
  assert_that (turned (0.1, 0.)) (near 8.8);
  (* The length of the push counts, not its part to the side. *)
  assert_that (turned (0.05, 0.3)) (near 4.4)

let test_while_running _ =
  let moves turn tilt =
    Pushes.while_running { turn; tilt; tilt_now = 24. } ~run_ms:3000.
  in
  assert_that (moves 0. 0.) (elements_are [ equal_to (sticks (0., 0.) 3000) ]);
  assert_that (moves (-6.16) 0.)
    (elements_are
       [ equal_to (sticks (-0.35, 0.) 200); equal_to (sticks (0., 0.) 2800) ]);
  (* Down is a push down. The rest of the longer push goes on alone. *)
  assert_that (moves 6.16 3.2725)
    (elements_are
       [
         equal_to (sticks (0.35, -0.35) 100);
         equal_to (sticks (0.35, 0.) 100);
         equal_to (sticks (0., 0.) 2800);
       ])

(* Around the turn, not in it, and not where the player stands. *)
let test_tilt_while_running _ =
  let turn = sticks (0.35, 0.) 200 in
  let stand = { (sticks (0., 0.) 50) with y = 0. } in
  let moves = [ stand; sticks (0., 0.) 60; turn; sticks (0., 0.) 900 ] in
  assert_that
    (Pushes.tilt_while_running moves ~tilt:(-3.2725) ~tilt_now:24.)
    (elements_are
       [
         equal_to stand;
         equal_to (sticks (0., 0.35) 60);
         equal_to turn;
         equal_to (sticks (0., 0.35) 40);
         equal_to (sticks (0., 0.) 860);
       ]);
  assert_that
    (Pushes.tilt_while_running moves ~tilt:0. ~tilt_now:24.)
    (equal_to moves)

let () =
  run_test_tt_main
    ("camera_pushes"
    >::: [
           "turned" >:: test_turned;
           "tilted" >:: test_tilted;
           "a weak push does nothing" >:: test_a_weak_push_does_nothing;
           "while running" >:: test_while_running;
           "tilt while running" >:: test_tilt_while_running;
         ])
