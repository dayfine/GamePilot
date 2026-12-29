(* The routes read before a run for the walks its plans name
   (Sv_autostory_series.Named_routes), from the program's own route files; and
   each file's first sticks keep clear of what it says stands there. *)

open OUnit2
open Matchers
module Routes = Sv_autostory_series.Named_routes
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

let maps = [ maps_of "station-1-to-2"; maps_of "station-2-to-3" ]

let test_each_route_once _ =
  assert_that
    (Routes.read ~maps [ by "station-2-to-3"; by_sticks; by "station-2-to-3" ])
    (is_ok_and_holds (field names (elements_are [ equal_to "station-2-to-3" ])))

let walk id args =
  Printf.sprintf {|{"id": "%s", "kind": "walk", "why": "w", "args": %s}|} id
    args

let in_branch ~then_ ~else_ =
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
  assert_that (Routes.read ~maps:[] [ by_sticks ]) (is_ok_and_holds is_empty)

let refused ~maps plans words _ =
  assert_that (Routes.read ~maps plans)
    (is_error_and_holds (all_of (List.map contains_substring words)))

let walk_of id route = walk id (walk_by route)

let sets_of plans =
  Result.bind (Routes.read ~maps plans) (fun routes -> Routes.sets routes plans)

let test_the_set_of_each_checkpoint _ =
  assert_that
    (sets_of [ by_sticks; by "station-1-to-2" ])
    (is_ok_and_holds (equal_to [ ("99.01-over", maps_of "station-1-to-2") ]));
  assert_that
    (sets_of [ by "station-2-to-3" ])
    (is_ok_and_holds (equal_to [ ("99.01-over", maps_of "station-2-to-3") ]))

let test_two_sets_in_a_checkpoint _ =
  let both =
    plan_of
      (walk_of "one" "station-1-to-2" ^ "," ^ walk_of "two" "station-2-to-3")
  in
  assert_that (sets_of [ both ])
    (is_error_and_holds
       (all_of
          (List.map contains_substring
             [
               "99.01-over"; maps_of "station-1-to-2"; maps_of "station-2-to-3";
             ])))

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
    (Result.map Routes.by_places
       (Routes.read ~maps:[ maps_of route ] [ by route ]))
    (is_ok_and_holds
       (field (List.assoc route)
          (field room (is_some_and (gt (module Float_ord) Room.touches)))))

let legs_file =
  {|{"legs": [{"leg": "on", "go": "ahead", "until": {"scene": "dialog"}}]}|}

let places_file =
  {|{"read_by": "maps", "ground": "lawn", "from": {"right": 0, "ahead": 0,
     "heading": 0}, "via": [], "goal": {"right": 0, "ahead": 9},
     "unplaced_s": 8, "described": {"landmarks": [], "sights": [], "legs": [{"leg": "on",
     "go": {"heading_deg": [0]}, "until": {"ground": "grass"}}]}}|}

let lawn : Sv_plan_format.Goal_route_decode.ground =
  { set = "1234"; hazards = [] }

let decode file =
  Routes.decode
    ~ground:(fun _ -> Ok lawn)
    ~where:"f: "
    (Yojson.Safe.from_string file)

let kinds route =
  let routes = [ ("r", route) ] in
  (List.map fst (Routes.by_places routes), List.map fst (Routes.by_legs routes))

let test_what_leads_it _ =
  assert_that (decode legs_file)
    (is_ok_and_holds (field kinds (equal_to ([], [ "r" ]))));
  assert_that (decode places_file)
    (is_ok_and_holds (field kinds (equal_to ([ "r" ], []))))

(* What is wrong with it is told in the words of its own kind. *)
let test_a_kind_is_not_the_other _ =
  assert_that
    (decode {|{"legs": [], "via": []}|})
    (is_error_and_holds (contains_substring "via"));
  assert_that (decode "[]") (is_error_and_holds (contains_substring "f: "))

let test_legs_have_no_set _ =
  let sets file =
    Result.bind (decode file) (fun route ->
        Routes.sets [ ("r", route) ] [ by "r" ])
  in
  assert_that (sets legs_file) (is_ok_and_holds is_empty);
  assert_that (sets places_file)
    (is_ok_and_holds (equal_to [ ("99.01-over", "1234") ]))

let test_legs_need_no_maps _ =
  let without_maps file =
    Result.bind (decode file) (Routes.on_these_maps ~maps:[])
  in
  assert_that (without_maps legs_file)
    (is_ok_and_holds (field kinds (equal_to ([], [ "r" ]))));
  assert_that (without_maps places_file)
    (is_error_and_holds (contains_substring "GAMEPILOT_SV_PLACE_MAPS"))

let () =
  run_test_tt_main
    ("named routes"
    >::: [
           "each route once" >:: test_each_route_once;
           "in either arm of a branch" >:: test_in_either_arm;
           "none without maps" >:: test_none_without_maps;
           "no maps"
           >:: refused ~maps:[]
                 [ by "station-2-to-3" ]
                 [ "99.01-over, over"; "GAMEPILOT_SV_PLACE_MAPS" ];
           "another set of maps"
           >:: refused ~maps:[ "1234"; "5678" ]
                 [ by "station-2-to-3" ]
                 [
                   maps_of "station-2-to-3";
                   "GAMEPILOT_SV_PLACE_MAPS";
                   "1234, 5678";
                 ];
           "the set of each checkpoint" >:: test_the_set_of_each_checkpoint;
           "two sets in a checkpoint" >:: test_two_sets_in_a_checkpoint;
           "what leads it" >:: test_what_leads_it;
           "a kind is not the other" >:: test_a_kind_is_not_the_other;
           "legs have no set" >:: test_legs_have_no_set;
           "legs need no maps" >:: test_legs_need_no_maps;
           "no such file"
           >:: refused ~maps
                 [ by "over-the-hill" ]
                 [ "99.01-over"; "routes/over-the-hill.json" ];
           "an opening keeps clear"
           >::: List.map
                  (fun route -> route >:: test_its_opening_keeps_clear route)
                  routes;
         ])
