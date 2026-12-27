(* The path a planner answers with (Sv_ways.Planned_path). *)
open OUnit2
open Matchers
module Path = Sv_ways.Planned_path
module Route = Sv_rules.Goal_route

let place x y : Route.point = { x; y }

let path : Path.t =
  {
    from = { x = 1.; y = 0.; heading = 90. };
    points = [ place 1. 4.; place 5. 4.; place 5. 9. ];
    camera = Turns;
    ending = Last_point;
  }

let points (path : Path.t) = path.points
let ending (path : Path.t) = path.ending

(* Its one point is so far off that a start a little aside changes nothing. *)
let test_straight_on _ =
  let straight = Path.straight Stays path.from ~heading:(-90.) ~for_ms:2_000 in
  assert_that (ending straight) (equal_to (Path.After_ms 2_000));
  assert_that (points straight)
    (elements_are
       [
         all_of
           [
             field
               (Route.bearing (place 1. 1.))
               (float_equal ~epsilon:1. (-90.));
             field (Route.distance (place 1. 0.)) (ge (module Float_ord) 50.);
           ];
       ])

let test_the_first_part _ =
  let two = Path.first 2_000 path in
  assert_that (ending two) (equal_to (Path.After_ms 2_000));
  assert_that (points two) (equal_to path.points);
  assert_that (ending (Path.first 1_000 two)) (equal_to (Path.After_ms 1_000));
  assert_that (Path.first 3_000 two) (equal_to two)

let test_the_points_left _ =
  let left x y = points (Path.rest_from path (place x y)) in
  assert_that (left 1. 2.) (equal_to path.points);
  assert_that (left 2. 4.2) (equal_to [ place 5. 4.; place 5. 9. ]);
  assert_that (left 5. 6.) (equal_to [ place 5. 9. ]);
  assert_that (left 5. 12.) (equal_to [ place 5. 9. ])

let () =
  run_test_tt_main
    ("planned path"
    >::: [
           "straight" >:: test_straight_on;
           "first" >:: test_the_first_part;
           "left" >:: test_the_points_left;
         ])
