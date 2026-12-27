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
           "covered from the leftmost map on"
           >:: test_covered_from_the_leftmost_map_on;
         ])
