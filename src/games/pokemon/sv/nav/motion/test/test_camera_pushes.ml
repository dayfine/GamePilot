(* The pushes that bring the camera round while the player runs
   (Sv_motion.Camera_pushes). At a push of .35 it turns 30.8 degrees a second and,
   looking 24 degrees down, tilts 32.725. *)
open OUnit2
open Matchers
module Pushes = Sv_motion.Camera_pushes

let sticks right_stick hold_ms : Sv_rules.Walk_args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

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

let () =
  run_test_tt_main
    ("camera_pushes" >::: [ "while running" >:: test_while_running ])
