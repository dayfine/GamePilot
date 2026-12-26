(* Sv_walk.Bend_played: a camera bend the old sticks have begun is only finished
   by the next ones. *)
open OUnit2
open Matchers
module Bend = Sv_walk.Bend_played

let move ?(right = 0.) hold_ms : Sv_rules.Walk_args.stick_move =
  let right_stick = (right, 0.) in
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let bend = [ move 1_000; move ~right:0.5 300; move 2_000 ]
let ms = equal_to ~printer:string_of_int

let times_the_turn_between _ =
  let turning ~from_ms ~to_ms = Bend.turning_ms ~from_ms ~to_ms bend in
  assert_that (turning ~from_ms:0 ~to_ms:1_000) (ms 0);
  assert_that (turning ~from_ms:900 ~to_ms:1_080) (ms 80);
  assert_that (turning ~from_ms:1_100 ~to_ms:1_200) (ms 100);
  assert_that (turning ~from_ms:1_200 ~to_ms:9_000) (ms 100)

let finishes_the_bend _ =
  let left = Bend.without ~ms:80 bend in
  let all = 3_300 in
  assert_that (Bend.turning_ms ~from_ms:0 ~to_ms:all left) (ms 220);
  assert_that (Sv_walk.Timed_sticks.total_ms left) (ms all)

let leaves_the_next_bend _ =
  let left = Bend.without ~ms:300 (bend @ bend) in
  assert_that (Bend.turning_ms ~from_ms:0 ~to_ms:3_300 left) (ms 0);
  assert_that (Bend.turning_ms ~from_ms:3_300 ~to_ms:6_600 left) (ms 300)

let () =
  run_test_tt_main
    ("bend_played"
    >::: [
           "times the turn between" >:: times_the_turn_between;
           "finishes the bend" >:: finishes_the_bend;
           "leaves the next bend" >:: leaves_the_next_bend;
         ])
