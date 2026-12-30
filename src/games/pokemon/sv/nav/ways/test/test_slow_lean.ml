open OUnit2
open Matchers
module Lean = Sv_ways.Slow_lean

let is = float_equal ~epsilon:0.1

(* Pictures every 100 ms from one time until another. *)
let after ?(lean = Lean.none) ?(lead = 0.) ~wanted (from_ms, until_ms) =
  let times = List.init (((until_ms - from_ms) / 100) + 1) (fun i -> i) in
  let look lean i =
    let at_ms = float_of_int (from_ms + (i * 100)) in
    Lean.look lean ~at_ms ~lead ~wanted
  in
  List.fold_left look lean times

let deg = Lean.heading ~lead:0.

let test_little_by_little _ =
  assert_that (deg (after ~wanted:40. (0, 0))) (is 0.);
  assert_that (deg (after ~wanted:40. (0, 1_000))) (is 8.8);
  assert_that (deg (after ~wanted:40. (0, 4_000))) (is 25.3);
  assert_that (deg (after ~wanted:40. (0, 40_000))) (is 40.);
  assert_that (deg (after ~wanted:(-40.) (0, 40_000))) (is (-40.))

let test_back_again _ =
  let lean = after ~wanted:40. (0, 40_000) in
  assert_that (deg (after ~lean ~wanted:0. (40_100, 44_000))) (is 14.7);
  assert_that (deg (after ~lean ~wanted:0. (40_100, 80_000))) (is 0.)

(* As often as the pictures come. *)
let test_by_time _ =
  let look lean at_ms = Lean.look lean ~at_ms ~lead:0. ~wanted:40. in
  let lean = List.fold_left look Lean.none [ 0.; 500.; 1_000. ] in
  assert_that (deg lean) (is 8.8)

let test_after_a_battle _ =
  let lean = after ~wanted:0. (0, 1_000) in
  let after_ms ms = deg (after ~lean ~wanted:40. (ms, ms)) in
  assert_that (after_ms 1_500) (is 4.7);
  assert_that (after_ms 60_000) (is 4.7);
  assert_that (after_ms 500) (is 0.)

let test_all_round _ =
  let lean = after ~lead:170. ~wanted:(-150.) (0, 40_000) in
  assert_that (Lean.heading lean ~lead:170.) (is (-150.));
  assert_that (Lean.heading lean ~lead:20.) (is 60.)

let suite =
  "a slow lean"
  >::: [
         "little by little" >:: test_little_by_little;
         "back again" >:: test_back_again;
         "by time, not by pictures" >:: test_by_time;
         "after a battle" >:: test_after_a_battle;
         "all round" >:: test_all_round;
       ]

let () = run_test_tt_main suite
