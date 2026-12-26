(* The routes read before a run for its walks by places
   (Sv_autostory_series.Place_routes), from the program's own route files. *)

open OUnit2
open Matchers
module Routes = Sv_autostory_series.Place_routes

let plan walk =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "sv", "execution": {},
       "checkpoint": {"id": "99.01-over", "title": "t", "events":
         [{"id": "over", "kind": "walk", "why": "w", "args": %s}]}}|}
    walk
  |> Yojson.Safe.from_string
  |> Sv_engine.Plan_decode.decode ~source:"over"
  |> function
  | Ok plan -> plan
  | Error e -> assert_failure e

let by route =
  plan
    (Printf.sprintf {|{"way_from": {"route": "%s"}, "wild": "flee_and_go"}|}
       route)

let by_sticks = plan {|{"timed_sticks": [[0, 1, 500]]}|}
let names = List.map fst

let test_each_route_once _ =
  assert_that
    (Routes.read ~maps:true
       [ by "station-2-to-3"; by_sticks; by "station-2-to-3" ])
    (is_ok_and_holds (field names (elements_are [ equal_to "station-2-to-3" ])))

let test_none_without_maps _ =
  assert_that (Routes.read ~maps:false [ by_sticks ]) (is_ok_and_holds is_empty)

let refused ~maps plans words _ =
  assert_that (Routes.read ~maps plans)
    (is_error_and_holds (all_of (List.map contains_substring words)))

let () =
  run_test_tt_main
    ("place routes"
    >::: [
           "each route once" >:: test_each_route_once;
           "none without maps" >:: test_none_without_maps;
           "no maps"
           >:: refused ~maps:false
                 [ by "station-2-to-3" ]
                 [ "99.01-over, over"; "GAMEPILOT_SV_PLACE_MAPS" ];
           "no such file"
           >:: refused ~maps:true
                 [ by "over-the-hill" ]
                 [ "99.01-over"; "routes/over-the-hill/places.json" ];
         ])
