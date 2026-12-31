(* How far the walking camera is tilted for where the grass ahead ends
   (Sv_motion.Camera_level). *)

open OUnit2
open Matchers
module Level = Sv_motion.Camera_level

let is by = float_equal ~epsilon:1e-6 by

(* 540 rows above the middle, as Sv_readers.Grass_edge gives the top row. *)
let top =
  Float.atan (-540. /. Sv_rules.Camera_focal.full_hd_px) *. 180. /. Float.pi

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

(* The picture's own tilt tells the horizon; what the sticks have tilted since
   only shortens the step. *)
let test_tilted_since_the_picture _ =
  let step = Level.step_if_horizon Level ~edge_below:(-14.) in
  assert_that (step ~tilt:21. ~tilted:(-7.)) (is (-7.));
  assert_that (step ~tilt:21. ~tilted:2.) (is (-8.));
  assert_that (step ~tilt:22. ~tilted:(-7.)) (is 0.)

(* A hill ends the grass above the horizon. *)
let test_never_up_past_level _ =
  let step = Level.step_if_horizon Level in
  assert_that (step ~edge_below:(-20.) ~tilt:7. ~tilted:0.) (is (-7.));
  assert_that (step ~edge_below:(-20.) ~tilt:14. ~tilted:(-7.)) (is (-7.));
  assert_that (step ~edge_below:(-20.) ~tilt:5.9 ~tilted:0.) (is 0.);
  assert_that (step ~edge_below:(-20.) ~tilt:(-3.) ~tilted:0.) (is 0.);
  assert_that (step ~edge_below:7. ~tilt:(-3.) ~tilted:0.) (is 7.)

let test_grass_to_the_top_of_level_ground _ =
  let step = Level.step_if_horizon Level ~tilted:0. ~tilt:38. in
  assert_that (step ~edge_below:top) (is (-8.));
  assert_that (step ~edge_below:(top +. 0.1)) (is (-8.));
  assert_that (step ~edge_below:(top +. 0.3)) (is 0.)

(* Its horizon is at most 7 degrees above the top up to a tilt of 30.2. *)
let test_grass_to_the_top_of_a_slope _ =
  let step = Level.step_if_horizon May_slope ~edge_below:top ~tilted:0. in
  assert_that (step ~tilt:14.) (is (-8.));
  assert_that (step ~tilt:30.) (is (-8.));
  assert_that (step ~tilt:30.5) (is 0.);
  assert_that (step ~tilt:38.) (is 0.)

let test_down_to_a_given_tilt _ =
  let down tilt = Level.step_down_to 36. ~tilt in
  assert_that (down 15.) (is 8.);
  assert_that (down 29.) (is 7.);
  assert_that (down 31.) (is 0.);
  assert_that (down 50.) (is 0.)

let test_up_to_level _ =
  let up tilt = Level.step_up_to_level ~tilt in
  assert_that (up 36.) (is (-8.));
  assert_that (up 7.) (is (-7.));
  assert_that (up 5.9) (is 0.);
  assert_that (up (-10.)) (is 0.)

let () =
  run_test_tt_main
    ("camera level"
    >::: [
           "open ground" >:: test_open_ground;
           "only as the horizon" >:: test_only_as_the_horizon;
           "tilted since the picture" >:: test_tilted_since_the_picture;
           "never up past level" >:: test_never_up_past_level;
           "grass to the top of level ground"
           >:: test_grass_to_the_top_of_level_ground;
           "grass to the top of a slope" >:: test_grass_to_the_top_of_a_slope;
           "down to a given tilt" >:: test_down_to_a_given_tilt;
           "up to level" >:: test_up_to_level;
         ])
