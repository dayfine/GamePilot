(* Sv_ways.Landmarks_seen: where the landmarks of a route were seen last. *)
open OUnit2
open Matchers
open Sv_rules.Route_legs
open Made_up_legs
module Seen = Sv_ways.Landmarks_seen

let to_huts = leg ~toward:(To "huts") (Scene Dialog)
let past_tree on = leg ~toward:(Pass { landmark = "tree"; on }) (Scene Dialog)
let seen pictures = watch Seen.look ~step_ms:200. Seen.nothing pictures
let led ?(leg = to_huts) ~at_ms pictures = Seen.lead (seen pictures) leg ~at_ms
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

let test_each_landmark_by_its_name _ =
  let both = shows [ sight "huts" 20. 30.; sight "tree" (-30.) (-20.) ] in
  let past = past_tree Right in
  assert_that (led ~at_ms:600. [ (3, both) ]) (is 25.);
  assert_that (led ~leg:past ~at_ms:600. [ (3, both) ]) (is (-30.));
  assert_that (led ~leg:past ~at_ms:600. [ (3, huts) ]) is_none

let test_past_it_on_its_open_side _ =
  let past on = led ~leg:(past_tree on) ~at_ms:600. [ (3, tree) ] in
  assert_that (past Right) (is 20.);
  assert_that (past Left) (is 30.)

(* The last of the three was taken at 400 ms. *)
let test_for_ten_seconds _ =
  assert_that (led ~at_ms:10_400. [ (3, huts) ]) (is 25.);
  assert_that (led ~at_ms:10_401. [ (3, huts) ]) is_none

let test_shows_for_a_second _ =
  let shows ~at_ms = Seen.shows (seen [ (3, huts) ]) to_huts ~at_ms in
  assert_that (shows ~at_ms:1_400.) (equal_to true);
  assert_that (shows ~at_ms:1_401.) (equal_to false)

let () =
  run_test_tt_main
    ("where the landmarks were seen last"
    >::: [
           "three readings lead" >:: test_three_readings_lead;
           "the middle one" >:: test_the_middle_one;
           "each landmark by its name" >:: test_each_landmark_by_its_name;
           "past it on its open side" >:: test_past_it_on_its_open_side;
           "for ten seconds" >:: test_for_ten_seconds;
           "it shows for a second" >:: test_shows_for_a_second;
         ])
