(* The path through a route's places, round a rock from (-1, 7) to (1, 9)
   where it is in the way (Sv_ways.Clear_legs). *)
open OUnit2
open Matchers
module Legs = Sv_ways.Clear_legs
module Room = Sv_ways.Ground_room
module Route = Sv_rules.Goal_route
module Path = Sv_ways.Planned_path

type path = Path.t = {
  from : Sv_motion.Goal_walk.pose;
  points : Route.point list;
  camera : Path.camera;
  ending : Path.ending;
}
[@@deriving test_matcher]

let place x y : Route.point = { x; y }
let pose x y heading : Sv_motion.Goal_walk.pose = { x; y; heading }
let runs = Straight_runs.runs

let rock : Route.hazard =
  {
    id = "rock";
    kind = Rock;
    points = [ place (-1.) 7.; place 1. 7.; place 1. 9.; place (-1.) 9. ];
  }

let through ?(ground = [ rock ]) ?(runs = runs)
    (from : Sv_motion.Goal_walk.pose) places =
  Legs.through
    { ground = Room.known ground; line = place from.x from.y :: places }
    ~runs from places

(* The least room on the way. *)
let room_to hazards path =
  let run = Option.get (runs path) in
  Room.along (Room.known hazards) run.places

let room = room_to [ rock ]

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

(* From 0.1 inside the rock every way touches it; straight on leads 0.7 deep
   into it. *)
let test_the_most_room_where_none_is_free _ =
  assert_that
    (through (pose 0.3 7.1 0.) [ place 0. 20. ])
    (is_some_and
       (field room
          (all_of [ gt (module Float_ord) (-0.2); lt (module Float_ord) 0.1 ])))

(* Out of a dead end between two rocks: on through the gap of twice [half]
   between them, beside a drop, or back to [back], out to [out] and round one of
   them, well off the drop. *)
let out_of_a_dead_end ~half ~back ~out =
  let rock id side : Route.hazard =
    let at x y = place (side *. x) y in
    let points =
      [ at half 7.; at 2. 7.; at 2. back; at out back; at out 8.; at half 8. ]
    in
    { id; kind = Rock; points }
  in
  let drop : Route.hazard =
    { id = "drop"; kind = Drop; points = [ place 0.4 7.2; place 0.4 7.8 ] }
  in
  let ground = [ rock "left" (-1.); rock "right" 1.; drop ] in
  Option.map (room_to ground) (through ~ground (pose 0. 4. 0.) [ place 0. 20. ])

let free = is_some_and (ge (module Float_ord) 0.1)

let test_grazes_rather_than_runs_far_round _ =
  assert_that
    (out_of_a_dead_end ~half:0.05 ~back:(-4.) ~out:8.)
    (is_some_and
       (all_of [ gt (module Float_ord) (-0.1); lt (module Float_ord) 0.1 ]))

let test_runs_a_little_round_rather_than_grazes _ =
  assert_that (out_of_a_dead_end ~half:0.05 ~back:3. ~out:2.5) free

let test_runs_far_round_rather_than_into_a_rock _ =
  assert_that (out_of_a_dead_end ~half:(-0.2) ~back:(-4.) ~out:8.) free

let drop points : Route.hazard = { id = "drop"; kind = Drop; points }

(* Between the rock and the drop is the shorter way, 0.35 from both. *)
let test_round_the_side_without_the_drop _ =
  let drop = drop [ place 1.7 0.; place 1.7 12. ] in
  assert_that
    (through ~ground:[ rock; drop ] (pose 0.6 0. 0.) [ place 0. 20. ])
    (is_some_and
       (all_of
          [
            field room (ge (module Float_ord) 0.3);
            field (room_to [ drop ]) (ge (module Float_ord) 0.8);
          ]))

(* The shortest way there starts out too near to the drop. *)
let test_aside_of_the_camera_further_off_a_drop _ =
  let drop = drop [ place 0.02 (-0.38); place 0.99 (-4.18) ] in
  assert_that
    (through ~ground:[ drop ] (pose 0. 0. 0.) [ place (-0.92) (-0.57) ])
    (is_some_and (field (fun path -> path.camera) (equal_to Path.Follows)))

(* The place to run to aside of the camera, but for the drop beside it. *)
let test_not_aside_of_the_camera_along_a_drop _ =
  let drop = drop [ place 1.3 (-3.); place 1.3 3. ] in
  assert_that
    (through ~ground:[ drop ] (pose 0. 0. 0.) [ place 1. (-0.5) ])
    is_none

(* The turn on the run leads over the drop on every way round, and aside of the
   camera they come too near to it. *)
let test_never_over_a_drop _ =
  let drop = drop [ place 0.34 (-2.24); place 0.34 2.77 ] in
  let from = pose 0. 0. 0. in
  let over path =
    let run = Option.get (runs path) in
    Room.crosses_along (Room.known [ drop ]) run.places
  in
  assert_that (through ~ground:[ drop ] from [ place 0.6 2.65 ]) is_none;
  assert_that
    (through ~ground:[ drop ] from [ place 0.6 2.65; place 0.6 8. ])
    (is_some_and (field over (equal_to false)))

(* The points keep off the drop, but turning on the run the player swings out
   over it. *)
let test_nor_by_the_curve_of_a_turn _ =
  let drop = drop [ place 2. (-3.); place 2. 3. ] in
  let swings (path : Path.t) =
    let out (run : Path.run) =
      match (path.camera, run.places) with
      | Turns, here :: way -> { run with places = here :: place 4. 1. :: way }
      | _ -> run
    in
    Option.map out (runs path)
  in
  assert_that
    (through ~ground:[ drop ] ~runs:swings (pose 0. 0. 0.) [ place 0. 20. ])
    (is_some_and (field (fun path -> path.camera) (equal_to Path.Follows)))

(* Straight on leads over the drop only after more than is looked along. *)
let test_nor_over_one_far_off _ =
  let drop = drop [ place (-2.) 12.; place 2. 12. ] in
  let over path =
    Room.crosses_along (Room.known [ drop ]) (place 0. 0. :: path.points)
  in
  assert_that
    (through ~ground:[ drop ] (pose 0. 0. 0.) [ place 0. 20. ])
    (is_some_and (field over (equal_to false)))

let test_nowhere_to_run _ = assert_that (through (pose 0. 0. 0.) []) is_none

let () =
  run_test_tt_main
    ("clear legs"
    >::: [
           "straight" >:: test_straight_where_there_is_room;
           "round" >:: test_round_a_rock_on_the_run;
           "no way free" >:: test_the_most_room_where_none_is_free;
           "grazes, not far round" >:: test_grazes_rather_than_runs_far_round;
           "a little round" >:: test_runs_a_little_round_rather_than_grazes;
           "far round" >:: test_runs_far_round_rather_than_into_a_rock;
           "off a drop" >:: test_round_the_side_without_the_drop;
           "aside, further off" >:: test_aside_of_the_camera_further_off_a_drop;
           "aside by a drop" >:: test_not_aside_of_the_camera_along_a_drop;
           "never over a drop" >:: test_never_over_a_drop;
           "nor by a curve" >:: test_nor_by_the_curve_of_a_turn;
           "nor one far off" >:: test_nor_over_one_far_off;
           "too near" >:: test_a_place_too_near_to_turn_to;
           "left out" >:: test_a_first_place_no_turn_leads_to_is_left_out;
           "nowhere" >:: test_nowhere_to_run;
         ])
