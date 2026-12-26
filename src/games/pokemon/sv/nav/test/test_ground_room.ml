(* How near a way comes to rocks, walls and drops (Sv_nav.Ground_room): a rock
   from (2, 4) to (4, 6). *)
open OUnit2
open Matchers
module Room = Sv_nav.Ground_room
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }

let hazard kind points : Route.hazard =
  { id = "it"; kind; points = List.map (fun (x, y) -> place x y) points }

let rock = hazard Rock [ (2., 4.); (4., 4.); (4., 6.); (2., 6.) ]
let line = [ (2., 4.); (2., 6.) ]
let near = float_equal ~epsilon:0.01
let pose x y heading : Sv_nav.Goal_walk.pose = { x; y; heading }

let ahead hold_ms : Sv_rules.Walk_args.stick_move =
  {
    x = 0.;
    y = 1.;
    right_stick = (0., 0.);
    hold_ms;
    jump = false;
    dash = false;
  }

let test_a_place_beside_and_inside _ =
  assert_that (Room.at (Room.known [ rock ]) (place 1. 5.)) (near 1.);
  assert_that (Room.at (Room.known [ rock ]) (place 1. 3.)) (near 1.41);
  assert_that (Room.at (Room.known [ rock ]) (place 2.5 5.)) (near (-0.5));
  assert_that (Room.at Room.open_ground (place 1. 5.)) (float_equal infinity)

let test_a_line_has_no_inside _ =
  assert_that
    (Room.at (Room.known [ hazard Wall line ]) (place 3. 5.))
    (near 1.);
  assert_that
    (Room.at (Room.known [ hazard Drop line ]) (place 3. 5.))
    (near 0.95)

let along from moves =
  Room.along (Room.known [ rock ]) ~before:(0., 1.) from moves

let test_a_way_past_a_rock _ =
  assert_that (along (pose 1.5 0. 0.) [ ahead 9_000 ]) (near 0.5);
  assert_that (along (pose 3. 0. 0.) [ ahead 9_000 ]) (lt (module Float_ord) 0.);
  assert_that (along (pose 1.5 0. 0.) [ ahead 2_000 ]) (near 2.06);
  assert_that (along (pose 3. (-8.) 0.) [ ahead 9_000 ]) (near 6.)

(* Off the rock at once; along it. *)
let test_from_beside_a_rock _ =
  assert_that
    (along (pose 2. 5. (-90.)) [ ahead 3_000 ])
    (ge (module Float_ord) 0.1);
  assert_that (along (pose 2. 4. 0.) [ ahead 3_000 ]) (near 0.)

(* The rock is .5 to the right of the way: from .6 further right it is met. *)
let test_from_a_place_not_well_known _ =
  let from far =
    Room.from_around (Room.known [ rock ]) ~before:(0., 1.) ~rings:[ 0.; far ]
      (pose 1.5 0. 0.)
      [ ahead 5_000 ]
  in
  assert_that (from 0.2) (each (ge (module Float_ord) 0.29));
  assert_that (List.filter (fun room -> room < 0.) (from 0.6)) (size_is 1);
  assert_that (List.hd (from 0.6)) (near 0.5)

let () =
  run_test_tt_main
    ("ground room"
    >::: [
           "a place" >:: test_a_place_beside_and_inside;
           "a line" >:: test_a_line_has_no_inside;
           "a way" >:: test_a_way_past_a_rock;
           "around" >:: test_from_a_place_not_well_known;
           "from beside" >:: test_from_beside_a_rock;
         ])
