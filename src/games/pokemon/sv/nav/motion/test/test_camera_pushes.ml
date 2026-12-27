(* The pushes that bring the camera round while the player runs
   (Sv_motion.Camera_pushes). At a push of .35 it turns 30.8 degrees a second and,
   looking 24 degrees down, tilts 32.725. *)
open OUnit2
open Matchers
module Pushes = Sv_motion.Camera_pushes

let on_foot = Sv_motion.Motion.on_foot

let sticks right_stick hold_ms : Sv_rules.Walk_args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let test_while_running _ =
  let moves turn tilt =
    Pushes.while_running on_foot { turn; tilt; tilt_now = 24. } ~run_ms:3000.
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
    (Pushes.tilt_while_running on_foot moves ~tilt:(-3.2725) ~tilt_now:24.)
    (elements_are
       [
         equal_to stand;
         equal_to (sticks (0., 0.35) 60);
         equal_to turn;
         equal_to (sticks (0., 0.35) 40);
         equal_to (sticks (0., 0.) 860);
       ]);
  assert_that
    (Pushes.tilt_while_running on_foot moves ~tilt:0. ~tilt_now:24.)
    (equal_to moves);
  let short = [ sticks (0., 0.) 10; turn; sticks (0., 0.) 900 ] in
  assert_that
    (Pushes.tilt_while_running on_foot short ~tilt:(-3.2725) ~tilt_now:24.)
    (elements_are
       [
         equal_to (sticks (0., 0.) 10);
         equal_to turn;
         equal_to (sticks (0., 0.35) 100);
         equal_to (sticks (0., 0.) 800);
       ])

let () =
  run_test_tt_main
    ("camera_pushes"
    >::: [
           "while running" >:: test_while_running;
           "tilt while running" >:: test_tilt_while_running;
         ])
