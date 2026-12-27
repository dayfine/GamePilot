(* The one step the walk makes toward an error's end (Sv_motion.Bounded_step). *)

open OUnit2
open Matchers

let is by = float_equal ~epsilon:1e-6 by

let test_between_its_bounds _ =
  let toward = Sv_motion.Bounded_step.toward { least = 3.; most = 12. } in
  assert_that (toward 2.9) (is 0.);
  assert_that (toward (-2.9)) (is 0.);
  assert_that (toward 3.) (is 3.);
  assert_that (toward (-3.)) (is (-3.));
  assert_that (toward 11.) (is 11.);
  assert_that (toward 13.) (is 12.);
  assert_that (toward (-13.)) (is (-12.))

let () =
  run_test_tt_main
    ("bounded step" >::: [ "between its bounds" >:: test_between_its_bounds ])
