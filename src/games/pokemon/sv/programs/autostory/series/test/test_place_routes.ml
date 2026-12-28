(* The routes read before a run for its walks by places
   (Sv_autostory_series.Place_routes), from the program's own route files; and
   each file's first sticks keep clear of what it says stands there. *)

open OUnit2
open Matchers
module Routes = Sv_autostory_series.Place_routes
module Way = Sv_dodging.Place_way
module Room = Sv_ways.Ground_room

let plan_of event =
  Printf.sprintf
    {|{"format": "gamepilot-checkpoint/1", "game": "sv", "execution": {},
       "checkpoint": {"id": "99.01-over", "title": "t", "events": [%s]}}|}
    event
  |> Yojson.Safe.from_string
  |> Sv_engine.Plan_decode.decode ~source:"over"
  |> function
  | Ok plan -> plan
  | Error e -> assert_failure e

let plan walk =
  plan_of
    (Printf.sprintf {|{"id": "over", "kind": "walk", "why": "w", "args": %s}|}
       walk)

let walk_by route =
  Printf.sprintf
    {|{"route": "%s", "wild": "flee_and_go", "end": "dialog_race"}|} route

let by route = plan (walk_by route)
let sticks = {|{"timed_sticks": [[0, 1, 500]]}|}
let by_sticks = plan sticks
let names = List.map fst
let folder = "../../"

let field_of file key =
  Yojson.Safe.Util.(member key (Yojson.Safe.from_file file) |> to_string)

(* The set a route's ground is drawn on. *)
let maps_of route =
  let ground = field_of (folder ^ "routes/" ^ route ^ ".json") "ground" in
  field_of (folder ^ "grounds/" ^ ground ^ ".json") "maps"

let maps = Some (maps_of "station-2-to-3")

let test_each_route_once _ =
  assert_that
    (Routes.read ~maps [ by "station-2-to-3"; by_sticks; by "station-2-to-3" ])
    (is_ok_and_holds (field names (elements_are [ equal_to "station-2-to-3" ])))

let in_branch ~then_ ~else_ =
  let walk id args =
    Printf.sprintf {|{"id": "%s", "kind": "walk", "why": "w", "args": %s}|} id
      args
  in
  plan_of
    (Printf.sprintf
       {|{"id": "either", "kind": "branch", "why": "w", "when": "poisoned",
          "then": [%s], "else": [%s]}|}
       (walk "one" then_) (walk "other" else_))

let test_in_either_arm _ =
  let holds_it =
    is_ok_and_holds (field names (elements_are [ equal_to "station-2-to-3" ]))
  in
  let route = walk_by "station-2-to-3" in
  assert_that
    (Routes.read ~maps [ in_branch ~then_:route ~else_:sticks ])
    holds_it;
  assert_that
    (Routes.read ~maps [ in_branch ~then_:sticks ~else_:route ])
    holds_it

let test_none_without_maps _ =
  assert_that (Routes.read ~maps:None [ by_sticks ]) (is_ok_and_holds is_empty)

let refused ~maps plans words _ =
  assert_that (Routes.read ~maps plans)
    (is_error_and_holds (all_of (List.map contains_substring words)))

let routes =
  Array.to_list (Sys.readdir (folder ^ "routes"))
  |> List.map Filename.remove_extension

let test_its_opening_keeps_clear route _ =
  let on_foot = Sv_motion.Motion.on_foot in
  let room (read : Sv_rules.Goal_route.t) =
    Way.opening
      (Way.make read ~read:(fun _ -> None) ~read_in_battle:(fun () -> None))
      on_foot
    |> Sv_ways.Path_sticks.runs on_foot ~before:(0., 0.)
    |> Option.map (fun (run : Sv_ways.Planned_path.run) ->
           Room.along (Room.known read.hazards) run.places)
  in
  assert_that
    (Routes.read ~maps:(Some (maps_of route)) [ by route ])
    (is_ok_and_holds
       (field (List.assoc route)
          (field room (is_some_and (gt (module Float_ord) Room.touches)))))

let () =
  run_test_tt_main
    ("place routes"
    >::: [
           "each route once" >:: test_each_route_once;
           "in either arm of a branch" >:: test_in_either_arm;
           "none without maps" >:: test_none_without_maps;
           "no maps"
           >:: refused ~maps:None
                 [ by "station-2-to-3" ]
                 [ "99.01-over, over"; "GAMEPILOT_SV_PLACE_MAPS" ];
           "another set of maps"
           >:: refused ~maps:(Some "1234")
                 [ by "station-2-to-3" ]
                 [ Option.get maps; "GAMEPILOT_SV_PLACE_MAPS"; "1234" ];
           "no such file"
           >:: refused ~maps
                 [ by "over-the-hill" ]
                 [ "99.01-over"; "routes/over-the-hill.json" ];
           "an opening keeps clear"
           >::: List.map
                  (fun route -> route >:: test_its_opening_keeps_clear route)
                  routes;
         ])
