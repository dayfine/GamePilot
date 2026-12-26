(* How far the walking camera is tilted for where the grass ahead ends
   (Sv_nav.Camera_level). *)

open OUnit2
open Matchers
module Level = Sv_nav.Camera_level

let is by = float_equal ~epsilon:1e-6 by
let top = -23.2

let test_open_ground _ =
  let step = Level.step ~tilted:0. in
  assert_that (step ~edge_below:(-5.9)) (is 0.);
  assert_that (step ~edge_below:(-7.)) (is (-7.));
  assert_that (step ~edge_below:(-20.)) (is (-8.));
  assert_that (step ~edge_below:20.) (is 8.);
  assert_that (Level.step ~edge_below:(-20.) ~tilted:(-15.)) (is 0.)

let test_only_as_the_horizon _ =
  let step = Level.step_if_open ~lost:true ~tilted:0. in
  assert_that (step ~edge_below:(-14.) ~tilt:15.) (is (-8.));
  (* A slope that ends 18 degrees below the horizon; a bank. *)
  assert_that (step ~edge_below:(-14.) ~tilt:32.) (is 0.);
  assert_that (step ~edge_below:(-14.3) ~tilt:26.) (is 0.);
  assert_that (step ~edge_below:(-4.8) ~tilt:15.) (is 0.);
  assert_that (step ~edge_below:12. ~tilt:35.) (is 0.)

let test_grass_to_the_top _ =
  let step = Level.step_if_open ~lost:true ~edge_below:top in
  assert_that (step ~tilt:38. ~tilted:0.) (is (-8.));
  (* A hill ahead: level is the highest it looks. *)
  assert_that (step ~tilt:14. ~tilted:(-7.)) (is (-7.));
  assert_that (step ~tilt:5. ~tilted:0.) (is 0.)

(* So a slope looks too from a camera that looks down: it is left as it is
   while places may be read. From one that does not, it is no slope. *)
let test_grass_to_the_top_while_places_are_read _ =
  let step = Level.step_if_open ~lost:false ~edge_below:top ~tilted:0. in
  assert_that (step ~tilt:38.) (is 0.);
  assert_that (step ~tilt:14.) (is (-8.))

let () =
  run_test_tt_main
    ("camera level"
    >::: [
           "open ground" >:: test_open_ground;
           "only as the horizon" >:: test_only_as_the_horizon;
           "grass to the top" >:: test_grass_to_the_top;
           "grass to the top while places are read"
           >:: test_grass_to_the_top_while_places_are_read;
         ])
