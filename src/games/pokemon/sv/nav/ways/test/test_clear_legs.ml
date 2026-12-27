(* The path through a route's places, round a rock from (-1, 7) to (1, 9)
   where it is in the way (Sv_ways.Clear_legs). *)
open OUnit2
open Matchers
module Legs = Sv_ways.Clear_legs
module Room = Sv_ways.Ground_room
module Route = Sv_rules.Goal_route
module Path = Sv_ways.Planned_path

type path = Path.t = {
  from : Sv_nav.Goal_walk.pose;
  points : Route.point list;
  camera : Path.camera;
  ending : Path.ending;
}
[@@deriving test_matcher]

let place x y : Route.point = { x; y }
let pose x y heading : Sv_nav.Goal_walk.pose = { x; y; heading }
let runs = Straight_runs.runs

let rock : Route.hazard =
  {
    id = "rock";
    kind = Rock;
    points = [ place (-1.) 7.; place 1. 7.; place 1. 9.; place (-1.) 9. ];
  }

let through ?(ground = [ rock ]) from places =
  Legs.through { ground = Room.known ground; line = places } ~runs from places

(* The least room on the way. *)
let room path =
  let run = Option.get (runs path) in
  Room.along (Room.known [ rock ]) run.places

let test_straight_where_there_is_room _ =
  let places = [ place 2. 5.; place 2. 20. ] and from = pose 2. 0. 0. in
  assert_that (through from places)
    (is_some_and
       (match_path ~from:(equal_to from) ~points:(equal_to places)
          ~camera:(equal_to Path.Turns) ~ending:(equal_to Path.Last_point)))

let test_round_a_rock_on_the_run _ =
  assert_that
    (through (pose 0.3 2. 0.) [ place 0. 20. ])
    (is_some_and
       (all_of
          [
            field room (ge (module Float_ord) 0.1);
            field (fun path -> List.length path.points) (gt (module Int_ord) 1);
            field
              (fun path -> List.nth path.points (List.length path.points - 1))
              (equal_to (place 0. 20.));
          ]))

(* No turn on the run leads there: the player runs to it aside of the camera. *)
let test_a_place_too_near_to_turn_to _ =
  assert_that
    (through ~ground:[] (pose 0. 0. 0.) [ place 1. (-0.5) ])
    (is_some_and (field (fun path -> path.camera) (equal_to Path.Follows)))

let test_a_first_place_no_turn_leads_to_is_left_out _ =
  assert_that
    (through ~ground:[] (pose 0. 0. 0.) [ place 1. 0.; place 0. 20. ])
    (is_some_and (field (fun path -> path.points) (equal_to [ place 0. 20. ])))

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
           "left out" >:: test_a_first_place_no_turn_leads_to_is_left_out;
           "nowhere" >:: test_nowhere_to_run;
         ])
