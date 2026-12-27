(* Which point maps to read a picture in (Sv_place.Place_maps), on made-up maps
   along a straight run north. *)
open OUnit2
open Matchers
module Maps = Sv_place.Place_maps

let map y : Maps.map =
  {
    name = Printf.sprintf "m%.0f" y;
    stand = { player = { x = 0.; y; heading = 0. }; tilt = 12. };
  }

let maps = List.map map [ 0.; 1.; 2.; 3.; 4.; 5. ]
let names = List.map (fun (m : Maps.map) -> m.name)

let test_nearest_three _ =
  assert_that
    (names (Maps.nearest maps { x = 0.; y = 2.9; heading = 0. }))
    (elements_are [ equal_to "m3"; equal_to "m2"; equal_to "m4" ])

let straight_on = List.init 12 (fun i -> map (float_of_int i))
let is = equal_to ~printer:Fun.id

let after ?(course = 0.) ?(maps = straight_on) misses =
  Maps.after_misses maps ~course ~misses { x = 0.; y = 5.1; heading = 90. }
  |> names |> String.concat " "

let test_others_by_turns_after_a_miss _ =
  assert_that (after 0) (is "m5 m6 m4");
  assert_that (after 1) (is "m5 m6 m4 m3 m2 m1");
  assert_that (after 2) (is "m5 m6 m4 m8 m7 m9");
  assert_that (after 3) (is (after 1));
  assert_that (after 4) (is (after 2))

let test_others_lie_along_the_course _ =
  assert_that (after ~course:180. 1) (is (after 2));
  let to_the_right : Maps.map =
    {
      name = "right";
      stand = { player = { x = 2.5; y = 5.1; heading = 0. }; tilt = 12. };
    }
  in
  let maps = to_the_right :: straight_on in
  assert_that (after ~maps ~course:90. 2) (is "m5 m6 m4 right m7 m3")

let test_a_place_near_the_count _ =
  let near y =
    Maps.near_the_count
      { x = 0.; y = 5.; heading = 0. }
      { x = 0.; y; heading = 170. }
  in
  let is = equal_to ~printer:string_of_bool in
  assert_that (near 6.) (is true);
  assert_that (near 6.1) (is false);
  assert_that (near 3.9) (is false)

let looks_down tilt : Wire.Camera_place.hit =
  let level : Wire.Camera_place.camera =
    { x = 0.; y = 0.; z = 0.; yaw = 0.; tilt = 0. }
  in
  {
    camera = { level with tilt };
    inliers = 100;
    matched = 50;
    rival = 5;
    roll = 0.;
    sd = level;
  }

(* A map that found no camera says nothing of the tilt. *)
let test_the_tilt_of_the_maps_that_found_it _ =
  let tilt hits = Maps.tilt ~maps { seq = 7; t_ms = 2300.; hits } in
  assert_that
    (tilt [ Some (looks_down 10.); None; Some (looks_down 20.) ])
    (equal_to (Some 15.));
  assert_that (tilt [ Some (looks_down 10.); None ]) (equal_to None)

(* These maps stand at right 0. *)
let test_covered_from_the_leftmost_map_on _ =
  let covered x = Maps.covered maps { x; y = 9.; heading = 0. } in
  let is = equal_to ~printer:string_of_bool in
  assert_that (covered (-0.1)) (is false);
  assert_that (covered 0.) (is true);
  assert_that (covered 3.) (is true);
  assert_that (Maps.covered [] { x = 0.; y = 0.; heading = 0. }) (is false)

let () =
  run_test_tt_main
    ("place_maps"
    >::: [
           "the three nearest maps" >:: test_nearest_three;
           "others by turns after a miss" >:: test_others_by_turns_after_a_miss;
           "others lie along the course" >:: test_others_lie_along_the_course;
           "a place near the count" >:: test_a_place_near_the_count;
           "the tilt of the maps that found it"
           >:: test_the_tilt_of_the_maps_that_found_it;
           "covered from the leftmost map on"
           >:: test_covered_from_the_leftmost_map_on;
         ])
