(* The plan decoder for a waypoint route (Waypoint_route_decode) on args
   written inline as JSON text, as a plan's event holds them; no plan file is
   read and no game is played. *)

open OUnit2
open Matchers
open Engine_plan_format

(* Re-declared so [ppx_test_matcher] derives the matchers and [show] prints a
   mismatch. *)
type point = Stick_walk.Map_leg.point = { x : float; y : float }
[@@deriving test_matcher, show]

type waypoint = Stick_walk.Map_leg.waypoint = {
  name : string;
  pin : point;
  stop_radius : float;
}
[@@deriving test_matcher, show]

type move_method = Stick_walk.Move_method.t =
  | Walk
  | Run
  | Ride
  | Ride_dash
  | Glide
  | Fly
[@@deriving show]

type route = Waypoint_route_decode.t = {
  by : move_method;
  waypoints : waypoint list;
}
[@@deriving test_matcher, show]

let where = "Test.plan.json: events[0].args."

let decode text =
  match Yojson.Safe.from_string text with
  | `Assoc args -> Waypoint_route_decode.route ~where args
  | _ -> Error "not an object"

let is_waypoint name ~x ~y ~stop_radius =
  match_waypoint ~name:(equal_to name)
    ~pin:(match_point ~x:(float_equal x) ~y:(float_equal y))
    ~stop_radius:(float_equal stop_radius)

let is_by m = equal_to ~printer:show_move_method m
let is_error_text text = is_error_and_holds (equal_to ~printer:Fun.id text)

let test_two_waypoints_in_order _ =
  assert_that
    (decode
       {|{"by": "walk", "route": [
           {"name": "the road entry", "to": [456, 231]},
           {"name": "the 100 spot", "to": [442, 227], "radius": 12}]}|})
    (is_ok_and_holds
       (match_route ~by:__
          ~waypoints:
            (elements_are
               [
                 is_waypoint "the road entry" ~x:456. ~y:231. ~stop_radius:0.;
                 is_waypoint "the 100 spot" ~x:442. ~y:227. ~stop_radius:12.;
               ])))

let test_decimal_point_and_radius _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1.5, 2.25], "radius": 0.5}]}|})
    (is_ok_and_holds
       (match_route ~by:__
          ~waypoints:
            (elements_are [ is_waypoint "a" ~x:1.5 ~y:2.25 ~stop_radius:0.5 ])))

let test_by_defaults_to_walk _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1, 2]}]}|})
    (is_ok_and_holds (match_route ~by:(is_by Walk) ~waypoints:__))

let test_by_names_each_method _ =
  let by name =
    Result.map
      (fun r -> r.by)
      (decode
         (Printf.sprintf
            {|{"by": "%s", "route": [{"name": "a", "to": [1, 2]}]}|} name))
  in
  assert_that
    (List.map by [ "walk"; "run"; "ride"; "ride_dash"; "glide"; "fly" ])
    (elements_are
       (List.map is_ok_and_holds
          [
            is_by Walk;
            is_by Run;
            is_by Ride;
            is_by Ride_dash;
            is_by Glide;
            is_by Fly;
          ]))

let test_unknown_method _ =
  assert_that
    (decode {|{"by": "swim", "route": [{"name": "a", "to": [1, 2]}]}|})
    (is_error_text
       "Test.plan.json: events[0].args.by must be \"walk\", \"run\", \"ride\", \
        \"ride_dash\", \"glide\" or \"fly\".")

let test_route_missing _ =
  assert_that
    (decode {|{"by": "walk"}|})
    (is_error_text "Test.plan.json: events[0].args.route is missing.")

let test_empty_route _ =
  assert_that (decode {|{"route": []}|})
    (is_error_text "Test.plan.json: events[0].args.route has no waypoints.")

let test_route_not_a_list _ =
  assert_that
    (decode {|{"route": {"name": "a"}}|})
    (is_error_text
       "Test.plan.json: events[0].args.route is not a list of waypoints.")

let test_point_not_a_pair _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1, 2, 3]}]}|})
    (is_error_text
       "Test.plan.json: events[0].args.route[0].to is not [x, y], two numbers.")

let test_name_missing _ =
  assert_that
    (decode {|{"route": [{"to": [1, 2]}]}|})
    (is_error_text "Test.plan.json: events[0].args.route[0].name is missing.")

let test_negative_radius _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1, 2], "radius": -1}]}|})
    (is_error_text
       "Test.plan.json: events[0].args.route[0].radius is not a number of map \
        units, 0 or more.")

let test_unknown_waypoint_field _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1, 2], "stop": 3}]}|})
    (is_error_text
       "Test.plan.json: events[0].args.route[0].stop is not a waypoint field \
        (name, to, radius).")

let test_second_waypoint_named_in_error _ =
  assert_that
    (decode {|{"route": [{"name": "a", "to": [1, 2]}, {"name": "b"}]}|})
    (is_error_text "Test.plan.json: events[0].args.route[1].to is missing.")

let () =
  run_test_tt_main
    ("waypoint_route_decode"
    >::: [
           "two waypoints in order" >:: test_two_waypoints_in_order;
           "a decimal point and radius" >:: test_decimal_point_and_radius;
           "by defaults to walk" >:: test_by_defaults_to_walk;
           "by names each method" >:: test_by_names_each_method;
           "an unknown method" >:: test_unknown_method;
           "route missing" >:: test_route_missing;
           "an empty route" >:: test_empty_route;
           "route not a list" >:: test_route_not_a_list;
           "a point not a pair" >:: test_point_not_a_pair;
           "a name missing" >:: test_name_missing;
           "a negative radius" >:: test_negative_radius;
           "an unknown waypoint field" >:: test_unknown_waypoint_field;
           "the second waypoint named in an error"
           >:: test_second_waypoint_named_in_error;
         ])
