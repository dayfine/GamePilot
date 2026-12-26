(* The sticks through a route's places, round a rock from (-1, 7) to (1, 9)
   where it is in the way (Sv_nav.Clear_legs). *)
open OUnit2
open Matchers
module Legs = Sv_nav.Clear_legs
module Room = Sv_nav.Ground_room
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }
let pose x y heading : Sv_nav.Goal_walk.pose = { x; y; heading }
let before = (0., 1.)

let rock : Route.hazard =
  {
    id = "rock";
    kind = Rock;
    points = [ place (-1.) 7.; place 1. 7.; place 1. 9.; place (-1.) 9. ];
  }

let through ?(ground = [ rock ]) from places =
  Legs.through { ground = Room.known ground; line = places } ~before from places

let room from moves = Room.along (Room.known [ rock ]) ~before from moves

let test_straight_where_there_is_room _ =
  let places = [ place 2. 20. ] and from = pose 2. 0. 0. in
  assert_that (through from places) (equal_to (through ~ground:[] from places))

let test_round_a_rock_on_the_run _ =
  let from = pose 0.3 2. 0. in
  assert_that
    (through from [ place 0. 20. ])
    (is_some_and (all_of [ field (room from) (ge (module Float_ord) 0.1) ]))

(* Inside the circle of a turn on the run: the left stick is aimed at it. *)
let test_a_place_too_near_to_turn_to _ =
  let aside (m : Sv_rules.Walk_args.stick_move) = m.x > 0.5 in
  assert_that
    (through ~ground:[] (pose 0. 0. 0.) [ place 1. (-0.5) ])
    (is_some_and (field (List.exists aside) (equal_to true)))

(* No turn leads off the rock right ahead: the player runs all the same. *)
let test_the_most_room_where_none_is_free _ =
  let from = pose 0. 6.8 0. in
  assert_that (through from [ place 0. 20. ]) (is_some_and __)

let test_nowhere_to_run _ = assert_that (through (pose 0. 0. 0.) []) is_none

let () =
  run_test_tt_main
    ("clear legs"
    >::: [
           "straight" >:: test_straight_where_there_is_room;
           "round" >:: test_round_a_rock_on_the_run;
           "no way free" >:: test_the_most_room_where_none_is_free;
           "too near" >:: test_a_place_too_near_to_turn_to;
           "nowhere" >:: test_nowhere_to_run;
         ])
