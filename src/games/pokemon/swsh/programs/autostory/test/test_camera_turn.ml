(* Unit tests for Swsh_autostory.Camera_turn.back_from_heading: the heading
   wrapped to -180..180, the stick pushed against it, held 10.8 ms a degree. *)

open OUnit2
open Matchers
module Camera_turn = Swsh_autostory.Camera_turn

let turns_back ~signed_deg ~x ~hold_ms =
  is_some_and
    (all_of
       [
         field
           (fun (t : Camera_turn.turn_back) -> t.signed_deg)
           (float_equal signed_deg);
         field (fun (t : Camera_turn.turn_back) -> t.x) (float_equal x);
         field
           (fun (t : Camera_turn.turn_back) -> float_of_int t.hold_ms)
           (float_equal ~epsilon:1. (float_of_int hold_ms));
       ])

let test_right_heading_turns_left _ =
  assert_that
    (Camera_turn.back_from_heading 90.)
    (turns_back ~signed_deg:90. ~x:(-1.) ~hold_ms:972)

let test_left_heading_turns_right _ =
  assert_that
    (Camera_turn.back_from_heading 270.)
    (turns_back ~signed_deg:(-90.) ~x:1. ~hold_ms:972)

let test_heading_wraps_to_half_turn _ =
  assert_that
    (Camera_turn.back_from_heading (-200.))
    (turns_back ~signed_deg:160. ~x:(-1.) ~hold_ms:1728)

let test_straight_ahead_no_turn _ =
  assert_that (Camera_turn.back_from_heading 0.) is_none;
  assert_that (Camera_turn.back_from_heading 360.) is_none

let () =
  run_test_tt_main
    ("camera_turn"
    >::: [
           "a right heading turns back left" >:: test_right_heading_turns_left;
           "a left heading turns back right" >:: test_left_heading_turns_right;
           "a heading wraps to -180..180" >:: test_heading_wraps_to_half_turn;
           "straight ahead needs no turn" >:: test_straight_ahead_no_turn;
         ])
