(* How far along a route the player is (Sv_place.Route_progress): from (0, 0)
   to a corner at (0, 10), then right to (10, 10) and on up. *)
open OUnit2
open Matchers
module Progress = Sv_place.Route_progress
module Route = Sv_rules.Goal_route

let at x y : Sv_motion.Goal_walk.pose = { x; y; heading = 0. }
let place x y : Route.point = { x; y }
let route = [ place 0. 0.; place 0. 10.; place 10. 10.; place 10. 20. ]
let start = Progress.start ~from:(place 0. (-5.))
let after poses = List.fold_left Progress.moved (start route) poses
let left poses = List.length (Progress.left (after poses))
let count = equal_to ~printer:string_of_int

let test_a_place_is_behind_across_its_line _ =
  assert_that (left [ at 0. 5. ]) (count 3);
  assert_that (Progress.behind (after [ at 0. 5. ])) (count 1);
  assert_that (left [ at 0. 9. ]) (count 3);
  assert_that (left [ at 0. 9.8 ]) (count 2);
  assert_that (left [ at (-4.) 15. ]) (count 2)

(* Up to a corner at (0, 10) and nearly or wholly back. *)
let test_a_sharp_corner_is_not_passed_early _ =
  let left_by back pose =
    start [ place 0. 0.; place 0. 10.; back ]
    |> Fun.flip Progress.moved pose
    |> Progress.left |> List.length
  in
  let about_turn = place 0. 0. and nearly_back = place 2. 0. in
  assert_that (left_by about_turn (at 0. 0.)) (count 2);
  assert_that (left_by about_turn (at 0. 9.8)) (count 1);
  assert_that (left_by nearly_back (at 0. 8.)) (count 2);
  assert_that (left_by nearly_back (at 0. 9.8)) (count 1)

let test_places_run_past_at_once _ = assert_that (left [ at 12. 11. ]) (count 1)

let test_what_is_behind_stays_behind _ =
  assert_that (left [ at 0. 10.; at 0. 5. ]) (count 2)

let test_a_flee_may_set_the_player_back _ =
  let set_back pose =
    Progress.set_back (after [ at 0. 10.; at 9. 10.5 ]) pose
    |> Progress.left |> List.length
  in
  assert_that (set_back (at 8. 10.)) (count 2);
  assert_that (set_back (at 10. 10.)) (count 1);
  assert_that (set_back (at 0. 5.)) (count 2)

let test_the_last_place_is_never_behind _ =
  assert_that (left [ at 10. 11.; at 10. 40. ]) (count 1)

let test_the_end _ =
  let on_the_last_way = after [ at 10. 11. ] in
  let ended pose = Progress.at_end on_the_last_way pose in
  assert_that (ended (at 10. 18.5)) (equal_to ~printer:string_of_bool false);
  assert_that (ended (at 10. 19.2)) (equal_to ~printer:string_of_bool true);
  assert_that (ended (at 10.4 19.2)) (equal_to ~printer:string_of_bool true);
  assert_that (ended (at 10.6 19.2)) (equal_to ~printer:string_of_bool false);
  assert_that (ended (at 9.4 19.2)) (equal_to ~printer:string_of_bool false);
  assert_that (ended (at 10.6 20.4)) (equal_to ~printer:string_of_bool false);
  assert_that (ended (at 11.5 20.6)) (equal_to ~printer:string_of_bool true);
  assert_that (ended (at 12.5 20.6)) (equal_to ~printer:string_of_bool false);
  assert_that
    (Progress.at_end (after []) (at 10. 20.))
    (equal_to ~printer:string_of_bool false);
  assert_that
    (Progress.end_heading on_the_last_way)
    (is_some_and (float_equal 0.))

let is want = equal_to ~printer:string_of_bool want

(* From (0, -5) to (0, 0). *)
let test_the_end_of_one_place _ =
  let one = start [ place 0. 0. ] in
  assert_that (Progress.at_end one (at 0. (-1.2))) (is false);
  assert_that (Progress.at_end one (at 0. (-0.8))) (is true);
  assert_that (Progress.at_end one (at 0. 1.5)) (is true);
  assert_that (Progress.end_heading one) (is_some_and (float_equal 0.));
  assert_that (Progress.end_heading (start [])) is_none

(* The last way leads up from (10, 10) to (10, 20). *)
let test_what_is_still_to_go _ =
  let on_the_last_way = after [ at 10. 11. ] in
  let to_go x y = Progress.to_go on_the_last_way (at x y) in
  assert_that (to_go 10. 18.9) (is true);
  assert_that (to_go 10. 19.1) (is false);
  assert_that (to_go 10. 23.) (is false);
  assert_that (to_go 11.9 20.6) (is false);
  assert_that (to_go 12.1 20.6) (is true);
  assert_that (to_go 7.9 20.6) (is true);
  assert_that (to_go 10.9 19.5) (is false);
  assert_that (to_go 11.1 19.5) (is true);
  assert_that (to_go 11.1 20.4) (is true);
  assert_that (to_go 8.9 19.5) (is true);
  assert_that (Progress.to_go (after []) (at 10. 20.)) (is true);
  assert_that (Progress.to_go (start []) (at 10. 20.)) (is false)

let test_the_direction_leaves_out_a_place_at_the_feet _ =
  let direction pose = Progress.direction (after [ at 0. 1. ]) pose in
  assert_that (direction (at 0. 5.)) (is_some_and (float_equal 0.));
  assert_that
    (direction (at 0. 9.))
    (is_some_and (float_equal ~epsilon:0.1 84.3));
  assert_that (Progress.direction (start []) (at 0. 0.)) is_none

let () =
  run_test_tt_main
    ("route progress"
    >::: [
           "behind across its line" >:: test_a_place_is_behind_across_its_line;
           "a sharp corner" >:: test_a_sharp_corner_is_not_passed_early;
           "several at once" >:: test_places_run_past_at_once;
           "stays behind" >:: test_what_is_behind_stays_behind;
           "set back" >:: test_a_flee_may_set_the_player_back;
           "the last one" >:: test_the_last_place_is_never_behind;
           "the end" >:: test_the_end;
           "the end of one place" >:: test_the_end_of_one_place;
           "still to go" >:: test_what_is_still_to_go;
           "direction" >:: test_the_direction_leaves_out_a_place_at_the_feet;
         ])
