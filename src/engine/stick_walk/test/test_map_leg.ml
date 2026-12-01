(* The shared map-leg planner at a made-up physics that is not PLZA's: 20 map
   units a second, there within 2, one correction. Reads are given as a list;
   no game is played. PLZA's own physics keeps its tests in
   src/games/pokemon/plza/actions/walk/test/test_map_leg.ml. *)

open OUnit2
open Matchers
open Stick_walk
open Map_leg

(* Re-declared so [ppx_deriving] derives its printer for a mismatch. *)
type move = Map_leg.move =
  | Arrived
  | Walk of { heading : float; hold_ms : int; correction : int }
  | Read_again
  | Off_target
  | Pin_not_read
[@@deriving show]

let fast_ride : Move_physics.t =
  { speed = 20.; arrive_within = 2.; corrections = 1 }

let p x y = { x; y }
let target = p 100. 100.

(* The move after each read, from a leg to [target]. *)
let moves ?(stop_radius = 0.) reads =
  let _, moves =
    List.fold_left
      (fun (leg, moves) read ->
        let leg, move = next leg read in
        (leg, move :: moves))
      (start fast_ride target ~stop_radius, [])
      reads
  in
  List.rev moves

let is_move = equal_to ~printer:show_move

let is_walk ~heading ~hold_ms ~correction =
  matching ~msg:"a walk"
    (function
      | Walk w -> Some (w.heading, (w.hold_ms, w.correction)) | _ -> None)
    (pair (float_equal heading)
       (equal_to ~printer:[%show: int * int] (hold_ms, correction)))

let test_hold_is_distance_over_speed _ =
  assert_that
    (moves [ Some (p 100. 140.) ])
    (elements_are [ is_walk ~heading:0. ~hold_ms:2000 ~correction:0 ])

let test_heading_is_clockwise_from_north _ =
  assert_that
    (moves [ Some (p 70. 100.) ])
    (elements_are [ is_walk ~heading:90. ~hold_ms:1500 ~correction:0 ])

let test_within_arrive_within_is_there _ =
  assert_that (moves [ Some (p 101.5 100.) ]) (elements_are [ is_move Arrived ])

let test_just_outside_arrive_within_walks _ =
  assert_that
    (moves [ Some (p 100. 103.) ])
    (elements_are [ is_walk ~heading:0. ~hold_ms:150 ~correction:0 ])

let test_one_correction_then_off_target _ =
  assert_that
    (moves [ Some (p 100. 140.); Some (p 100. 120.); Some (p 100. 110.) ])
    (elements_are
       [
         is_walk ~heading:0. ~hold_ms:2000 ~correction:0;
         is_walk ~heading:0. ~hold_ms:1000 ~correction:1;
         is_move Off_target;
       ])

let test_past_the_target_within_stop_radius_arrives _ =
  assert_that
    (moves ~stop_radius:10. [ Some (p 100. 140.); Some (p 100. 95.) ])
    (elements_are
       [ is_walk ~heading:0. ~hold_ms:2000 ~correction:0; is_move Arrived ])

let test_short_within_stop_radius_corrects _ =
  assert_that
    (moves ~stop_radius:10. [ Some (p 100. 140.); Some (p 100. 105.) ])
    (elements_are
       [
         is_walk ~heading:0. ~hold_ms:2000 ~correction:0;
         is_walk ~heading:0. ~hold_ms:250 ~correction:1;
       ])

let test_two_missed_reads_stop _ =
  assert_that
    (moves [ None; None ])
    (elements_are [ is_move Read_again; is_move Pin_not_read ])

(* Re-declared so [ppx_deriving] derives its printer for a mismatch. *)
type steering = Move_method.steering = Stick | Fly_map [@@deriving show]

let test_only_fly_picks_on_the_map _ =
  assert_that
    (List.map Move_method.steering [ Walk; Run; Ride; Ride_dash; Glide; Fly ])
    (equal_to ~printer:[%show: steering list]
       [ Stick; Stick; Stick; Stick; Stick; Fly_map ])

let () =
  run_test_tt_main
    ("stick_walk_map_leg"
    >::: [
           "hold is distance over speed" >:: test_hold_is_distance_over_speed;
           "heading is clockwise from north"
           >:: test_heading_is_clockwise_from_north;
           "within arrive_within is there"
           >:: test_within_arrive_within_is_there;
           "just outside arrive_within walks"
           >:: test_just_outside_arrive_within_walks;
           "one correction, then off target"
           >:: test_one_correction_then_off_target;
           "past the target within the stop radius arrives"
           >:: test_past_the_target_within_stop_radius_arrives;
           "short of the target within the stop radius corrects"
           >:: test_short_within_stop_radius_corrects;
           "two missed reads stop" >:: test_two_missed_reads_stop;
           "only fly picks on the map" >:: test_only_fly_picks_on_the_map;
         ])
