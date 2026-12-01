(* catch_in_zone's args (Catch_in_zone_args) as 03.10's and 03.11's plans
   write them, read from the plan files: each holds the route its catch walked
   when the waypoints were fixed in Wild_zone_one (the road entry (456, 231),
   then the 100 spot (442, 227) within 12; the 80 spot (408, 234) within 12).
   Also args a plan gets wrong, written inline. No game is played. *)

open OUnit2
open Matchers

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

type routes = Plza_story.Zone_catch.routes = {
  fourth_species : waypoint list option;
  fifth_species : waypoint list option;
}
[@@deriving test_matcher, show]

let plan_args id =
  let plan =
    Yojson.Safe.from_file (Filename.concat "../plans" (id ^ ".plan.json"))
  in
  let open Yojson.Safe.Util in
  match
    plan |> member "checkpoint" |> member "events" |> index 0 |> member "args"
  with
  | `Assoc args -> args
  | _ -> []

let of_text text =
  match Yojson.Safe.from_string text with
  | `Assoc args -> Plza_autostory.Catch_in_zone_args.of_args args
  | _ -> Error "not an object"

let is_waypoint name ~x ~y ~stop_radius =
  match_waypoint ~name:(equal_to name)
    ~pin:(match_point ~x:(float_equal x) ~y:(float_equal y))
    ~stop_radius:(float_equal stop_radius)

let is_error_text text = is_error_and_holds (equal_to ~printer:Fun.id text)

let test_fourth_species_route _ =
  assert_that
    (Plza_autostory.Catch_in_zone_args.of_args
       (plan_args "03.10-fourth-species"))
    (is_ok_and_holds
       (match_routes
          ~fourth_species:
            (is_some_and
               (elements_are
                  [
                    is_waypoint "the road entry" ~x:456. ~y:231. ~stop_radius:0.;
                    is_waypoint "the 100 spot" ~x:442. ~y:227. ~stop_radius:12.;
                  ]))
          ~fifth_species:is_none))

let test_fifth_species_route _ =
  assert_that
    (Plza_autostory.Catch_in_zone_args.of_args
       (plan_args "03.11-fifth-species"))
    (is_ok_and_holds
       (match_routes ~fourth_species:is_none
          ~fifth_species:
            (is_some_and
               (elements_are
                  [ is_waypoint "the 80 spot" ~x:408. ~y:234. ~stop_radius:12. ]))))

let test_no_args_no_routes _ =
  assert_that (of_text "{}")
    (is_ok_and_holds
       (match_routes ~fourth_species:is_none ~fifth_species:is_none))

let test_run_refused _ =
  assert_that
    (of_text
       {|{"fifth_species": {"by": "run", "route": [{"name": "a", "to": [1, 2]}]}}|})
    (is_error_text
       "fifth_species.by must be \"walk\": PLZA walks a map route by walk \
        alone.")

let test_unknown_key _ =
  assert_that
    (of_text {|{"sixth_species": {}}|})
    (is_error_text
       "sixth_species is not an arg of this action (fourth_species, \
        fifth_species)")

let test_bad_waypoint_named _ =
  assert_that
    (of_text {|{"fourth_species": {"route": [{"name": "a"}]}}|})
    (is_error_text "fourth_species.route[0].to is missing.")

let () =
  run_test_tt_main
    ("catch_in_zone_args"
    >::: [
           "03.10's fourth_species route" >:: test_fourth_species_route;
           "03.11's fifth_species route" >:: test_fifth_species_route;
           "no args, no routes" >:: test_no_args_no_routes;
           "by run refused" >:: test_run_refused;
           "an unknown key" >:: test_unknown_key;
           "a bad waypoint named" >:: test_bad_waypoint_named;
         ])
