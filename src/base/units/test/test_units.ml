(* Units.Milliseconds and Units.Degrees: the conversions, and the turns at their
   edges, each compared exactly. *)
open OUnit2
open Matchers
open Units

let exactly want = equal_to ~printer:string_of_float want
let ms (t : Milliseconds.t) = (t :> float)
let deg (t : Degrees.t) = (t :> float)

let turn from to_ =
  deg (Degrees.turn ~from:(Degrees.of_float from) ~to_:(Degrees.of_float to_))

let apart a b = deg (Degrees.apart (Degrees.of_float a) (Degrees.of_float b))

let seconds_both_ways _ =
  assert_that (ms (Milliseconds.of_seconds 1.5)) (exactly 1500.);
  assert_that
    (Milliseconds.in_seconds (Milliseconds.of_float 250.))
    (exactly 0.25)

let whole_milliseconds _ =
  assert_that (ms (Milliseconds.of_int 400)) (exactly 400.)

let sums_and_gaps _ =
  let a = Milliseconds.of_float 700. and b = Milliseconds.of_float 200. in
  assert_that (ms Milliseconds.(a + b)) (exactly 900.);
  assert_that (ms Milliseconds.(a - b)) (exactly 500.)

let the_shorter_way _ =
  assert_that (turn 10. 40.) (exactly 30.);
  assert_that (turn 40. 10.) (exactly (-30.));
  assert_that (turn 350. 20.) (exactly 30.);
  assert_that (turn 20. 350.) (exactly (-30.))

let half_a_turn_is_positive _ =
  assert_that (turn 0. 180.) (exactly 180.);
  assert_that (turn 180. 0.) (exactly 180.);
  assert_that (turn 0. (-180.)) (exactly 180.)

let more_than_one_turn _ =
  assert_that (turn 0. 730.) (exactly 10.);
  assert_that (turn 730. 0.) (exactly (-10.))

let apart_either_way _ =
  assert_that (apart 355. 5.) (exactly 10.);
  assert_that (apart 5. 355.) (exactly 10.);
  assert_that (apart 180. 0.) (exactly 180.);
  assert_that (apart 0. 180.) (exactly 180.);
  assert_that (apart 90. 90.) (exactly 0.)

let () =
  run_test_tt_main
    ("Units"
    >::: [
           "seconds both ways" >:: seconds_both_ways;
           "whole milliseconds" >:: whole_milliseconds;
           "sums and gaps" >:: sums_and_gaps;
           "the shorter way" >:: the_shorter_way;
           "half a turn is positive" >:: half_a_turn_is_positive;
           "more than one turn" >:: more_than_one_turn;
           "apart, either way" >:: apart_either_way;
         ])
