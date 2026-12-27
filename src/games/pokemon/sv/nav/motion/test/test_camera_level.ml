(* How far the walking camera is tilted for where the grass ahead ends
   (Sv_motion.Camera_level). *)

open OUnit2
open Matchers
module Level = Sv_motion.Camera_level

let is by = float_equal ~epsilon:1e-6 by
let top = -23.2

let test_open_ground _ =
  let step = Level.step ~tilted:0. in
  assert_that (step ~edge_below:(-5.9)) (is 0.);
  assert_that (step ~edge_below:(-7.)) (is (-7.));
  assert_that (step ~edge_below:(-20.)) (is (-8.));
  assert_that (step ~edge_below:20.) (is 8.);
  assert_that (step ~edge_below:6.) (is 6.);
  assert_that (Level.step ~edge_below:(-20.) ~tilted:(-15.)) (is 0.);
  assert_that (Level.step ~edge_below:(-20.) ~tilted:(-13.)) (is (-7.))

let test_only_as_the_horizon _ =
  let step = Level.step_if_horizon Level ~tilted:0. in
  assert_that (step ~edge_below:(-14.) ~tilt:15.) (is (-8.));
  assert_that (step ~edge_below:(-14.) ~tilt:21.) (is (-8.));
  (* Slopes and a bank that end further below where the horizon is. *)
  assert_that (step ~edge_below:(-14.) ~tilt:21.5) (is 0.);
  assert_that (step ~edge_below:(-14.) ~tilt:32.) (is 0.);
  assert_that (step ~edge_below:(-14.3) ~tilt:26.) (is 0.);
  assert_that (step ~edge_below:(-4.8) ~tilt:15.) (is 0.);
  assert_that (step ~edge_below:12. ~tilt:35.) (is 0.)

let test_grass_to_the_top _ =
  let step = Level.step_if_horizon Level ~edge_below:top in
  assert_that (step ~tilt:38. ~tilted:0.) (is (-8.));
  (* A hill ahead: level is the highest it looks. *)
  assert_that (step ~tilt:14. ~tilted:(-7.)) (is (-7.));
  assert_that (step ~tilt:6. ~tilted:0.) (is (-6.));
  assert_that (step ~tilt:5.9 ~tilted:0.) (is 0.)

(* A slope looks so too from a camera that looks well down. *)
let test_grass_to_the_top_of_a_slope _ =
  let step = Level.step_if_horizon May_slope ~edge_below:top in
  assert_that (step ~tilt:38. ~tilted:0.) (is 0.);
  assert_that (step ~tilt:14. ~tilted:0.) (is (-8.));
  assert_that (step ~tilt:14. ~tilted:(-7.)) (is (-7.))

let () =
  run_test_tt_main
    ("camera level"
    >::: [
           "open ground" >:: test_open_ground;
           "only as the horizon" >:: test_only_as_the_horizon;
           "grass to the top" >:: test_grass_to_the_top;
           "grass to the top of a slope" >:: test_grass_to_the_top_of_a_slope;
         ])
