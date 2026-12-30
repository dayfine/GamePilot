(* Sv_ways.Seen_early: where the landmark of the leg to come was seen. *)
open OUnit2
open Matchers
open Sv_rules.Route_legs
open Made_up_legs
module Early = Sv_ways.Seen_early

let to_huts = leg ~toward:(To "huts") (Scene Dialog)
let past_tree on = leg ~toward:(Pass { landmark = "tree"; on }) (Scene Dialog)

let led ?(next = Some to_huts) ~at_ms pictures =
  let look t = Early.look t ~next in
  Early.heading (watch look ~step_ms:200. Early.nothing pictures) ~at_ms

let is heading = is_some_and (float_equal ~epsilon:0.01 heading)
let huts = shows [ sight "huts" 20. 30. ]
let tree = shows [ sight "tree" 20. 30. ]

let test_three_readings_lead _ =
  assert_that (led ~at_ms:600. [ (2, huts) ]) is_none;
  assert_that (led ~at_ms:600. [ (3, huts) ]) (is 25.);
  assert_that (led ~at_ms:2_000. [ (2, huts); (6, nothing); (1, huts) ]) is_none

let test_the_middle_one _ =
  let far = shows [ sight "huts" 60. 70. ] in
  assert_that (led ~at_ms:600. [ (1, huts); (1, far); (1, huts) ]) (is 25.)

let test_only_the_leg's_to_come _ =
  assert_that (led ~at_ms:600. [ (3, tree) ]) is_none;
  assert_that (led ~next:None ~at_ms:600. [ (3, huts) ]) is_none

let test_past_it_on_its_open_side _ =
  let past on = led ~next:(Some (past_tree on)) ~at_ms:600. [ (3, tree) ] in
  assert_that (past Right) (is 20.);
  assert_that (past Left) (is 30.)

(* The last of the three was taken at 400 ms. *)
let test_for_ten_seconds _ =
  assert_that (led ~at_ms:10_400. [ (3, huts) ]) (is 25.);
  assert_that (led ~at_ms:10_401. [ (3, huts) ]) is_none

let () =
  run_test_tt_main
    ("the landmark of the leg to come, seen early"
    >::: [
           "three readings lead" >:: test_three_readings_lead;
           "the middle one" >:: test_the_middle_one;
           "only the leg's to come" >:: test_only_the_leg's_to_come;
           "past it on its open side" >:: test_past_it_on_its_open_side;
           "for ten seconds" >:: test_for_ten_seconds;
         ])
