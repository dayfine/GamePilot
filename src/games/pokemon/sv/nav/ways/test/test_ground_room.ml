(* How near a way comes to rocks, walls and drops (Sv_ways.Ground_room): a rock
   from (2, 4) to (4, 6). *)
open OUnit2
open Matchers
module Room = Sv_ways.Ground_room
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }

let hazard kind points : Route.hazard =
  { id = "it"; kind; points = List.map (fun (x, y) -> place x y) points }

let rock = hazard Rock [ (2., 4.); (4., 4.); (4., 6.); (2., 6.) ]
let line = [ (2., 4.); (2., 6.) ]
let near = float_equal ~epsilon:0.01

(* The places of a straight way at this heading, so far. *)
let ahead (x, y, heading) far =
  let angle = heading *. Float.pi /. 180. in
  let step = float_of_int Room.looked_along.every_ms /. 1000. in
  List.init
    (1 + Float.to_int (Float.round (far /. step)))
    (fun n ->
      let far = step *. float_of_int n in
      place (x +. (far *. sin angle)) (y +. (far *. cos angle)))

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

let along from far = Room.along (Room.known [ rock ]) (ahead from far)

let test_a_way_past_a_rock _ =
  assert_that (along (1.5, 0., 0.) 6.) (near 0.5);
  assert_that (along (3., 0., 0.) 6.) (lt (module Float_ord) 0.);
  assert_that (along (1.5, 0., 0.) 2.) (near 2.06);
  assert_that (along (3., -8., 0.) 6.) (near 6.)

(* Off the rock at once; along it. *)
let test_from_beside_a_rock _ =
  assert_that (along (2., 5., -90.) 3.) (ge (module Float_ord) 0.1);
  assert_that (along (2., 4., 0.) 3.) (near 0.)

(* The rock is .5 to the right of the way: from .6 further right it is met. *)
let test_from_a_place_not_well_known _ =
  let from far =
    Room.from_around (Room.known [ rock ]) ~rings:[ 0.; far ]
      (ahead (1.5, 0., 0.) 5.)
  in
  assert_that (from 0.2) (each (ge (module Float_ord) 0.29));
  assert_that (List.filter (fun room -> room < 0.) (from 0.6)) (size_is 1);
  assert_that (List.hd (from 0.6)) (near 0.5)

let test_a_start_inside_is_left_out _ =
  let from hazard =
    Room.from_around (Room.known [ hazard ]) ~rings:[ 0.; 0.5 ]
      [ place 1.55 5.; place 0. 5. ]
  in
  assert_that (from rock) (size_is 8);
  assert_that (from (hazard Drop [ (2.05, 4.); (2.05, 6.) ])) (size_is 8)

let test_across_a_line _ =
  let bent kind = Room.known [ hazard kind [ (0., 0.); (2., 2.); (4., 0.) ] ] in
  let over ?(kind = Route.Drop) from upto =
    Room.crosses (bent kind) from upto
  in
  let across = equal_to true and not_across = equal_to false in
  assert_that (over (place 1. 2.) (place 1. 0.)) across;
  assert_that (over ~kind:Wall (place 1. 2.) (place 1. 0.)) across;
  assert_that (over ~kind:Rock (place 1. 2.) (place 1. 0.)) not_across;
  assert_that (over (place 2. 3.) (place 2. 1.)) across;
  assert_that (over (place 1. 2.) (place 1. 1.)) across;
  assert_that (over (place 1. 1.) (place 1. 0.)) not_across;
  assert_that (over (place 1. 2.) (place 1. 1.1)) not_across;
  assert_that (over (place (-1.) 2.) (place (-1.) (-2.))) not_across

(* From .02 beside it, in steps of .05: nowhere nearer than at the start. *)
let test_over_a_drop_from_right_beside_it _ =
  let drop = hazard Drop [ (-3., 0.); (3., 0.) ] in
  let along heading =
    Room.along (Room.known [ drop ]) (ahead (0., -0.02, heading) 3.)
  in
  assert_that (along 0.) (lt (module Float_ord) 0.);
  assert_that (along 180.) (ge (module Float_ord) 0.1)

(* Its corners and points between them, a tenth apart at most, on the walk's
   plane: ahead, then right. *)
let test_the_outline_as_points _ =
  let points kind corners = Room.outline (Room.known [ hazard kind corners ]) in
  let drop = points Drop [ (2., 4.); (2., 4.22) ] in
  assert_that drop
    (elements_are
       (List.map
          (fun ahead -> pair (near ahead) (near 2.))
          [ 4.; 4.073; 4.147; 4.22 ]));
  assert_that
    (points Drop [ (2., 4.); (2.18, 4.18) ])
    (elements_are
       (List.map
          (fun off -> pair (near (4. +. off)) (near (2. +. off)))
          [ 0.; 0.06; 0.12; 0.18 ]));
  assert_that
    (points Wall [ (2., 4.); (2., 4.) ])
    (elements_are [ pair (near 4.) (near 2.) ]);
  let square = [ (2., 4.); (4., 4.); (4., 6.); (2., 6.) ] in
  let left_side = List.filter (fun (_, right) -> right = 2.) in
  assert_that (left_side (points Rock square)) (size_is 23);
  assert_that (left_side (points Wall square)) (size_is 2);
  assert_that (Room.outline Room.open_ground) is_empty;
  assert_that
    (Room.outline (Room.known [ rock; hazard Wall line ]))
    (size_is 105)

let () =
  run_test_tt_main
    ("ground room"
    >::: [
           "a place" >:: test_a_place_beside_and_inside;
           "a line" >:: test_a_line_has_no_inside;
           "a way" >:: test_a_way_past_a_rock;
           "around" >:: test_from_a_place_not_well_known;
           "around, inside" >:: test_a_start_inside_is_left_out;
           "across" >:: test_across_a_line;
           "over a drop" >:: test_over_a_drop_from_right_beside_it;
           "from beside" >:: test_from_beside_a_rock;
           "outline" >:: test_the_outline_as_points;
         ])
