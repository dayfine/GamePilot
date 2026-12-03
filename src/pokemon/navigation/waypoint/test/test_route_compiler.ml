open OUnit2
open Matchers
module M = Pokemon_waypoint.Waypoint_map
module Decode = Pokemon_waypoint.Decode
module RC = Pokemon_waypoint.Route_compiler

type stop_mode = M.stop_mode = Wall | Dialog | Door | Trainer_pan | Time
[@@deriving show]

type wall_slide = M.wall_slide = Left | Right | None [@@deriving show]

let eps = 1e-4
let near want = float_equal ~epsilon:eps want

let parse_ok json =
  match Decode.of_string json with
  | Ok m -> m
  | Error msg -> assert_failure ("unexpected decode error: " ^ msg)

let compile_ok ?config map ~from_node ~to_node =
  match RC.compile ?config map ~from_node ~to_node with
  | Ok legs -> legs
  | Error msg -> assert_failure ("unexpected compile error: " ^ msg)

let galar_route_2 =
  parse_ok
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "galar_route_2",
      "units_per_sec": 42.0,
      "camera_yaw_deg": 0.0,
      "nodes": {
        "wedgehurst_bridge": { "pos": [100, 420], "kind": "door" },
        "leon_pokeballs":    { "pos": [100, 340], "kind": "cutscene" },
        "lower_hedge_bend":  { "pos": [105, 250], "kind": "corner" },
        "youngster_jake":    { "pos": [165, 220], "kind": "trainer" },
        "upper_fence_corner":{ "pos": [165, 130], "kind": "corner" },
        "magnolia_yard":     { "pos": [210, 115], "kind": "landmark" }
      },
      "edges": [
        { "from": "wedgehurst_bridge", "to": "leon_pokeballs", "stop": "dialog",
          "reverse": { "stop": "door" } },
        { "from": "leon_pokeballs", "to": "lower_hedge_bend", "wall_slide": "left",
          "stop": "wall", "grass": true },
        { "from": "lower_hedge_bend", "to": "youngster_jake", "stop": "trainer_pan",
          "reverse": { "stop": "wall", "wall_slide": "right" } },
        { "from": "youngster_jake", "to": "upper_fence_corner", "wall_slide": "right",
          "stop": "wall", "grass": true },
        { "from": "upper_fence_corner", "to": "magnolia_yard", "stop": "dialog",
          "reverse": { "stop": "wall", "wall_slide": "left" } }
      ]
    }|}

let test_cardinal_headings _ =
  let o = { M.x = 100.0; y = 100.0 } in
  assert_that
    (RC.base_heading_deg ~from_pos:o ~to_pos:{ M.x = 100.0; y = 50.0 })
    (near 0.0);
  assert_that
    (RC.base_heading_deg ~from_pos:o ~to_pos:{ M.x = 150.0; y = 100.0 })
    (near 90.0);
  assert_that
    (RC.base_heading_deg ~from_pos:o ~to_pos:{ M.x = 100.0; y = 150.0 })
    (near 180.0);
  assert_that
    (RC.base_heading_deg ~from_pos:o ~to_pos:{ M.x = 50.0; y = 100.0 })
    (near 270.0)

let test_forward_galar_route_2 _ =
  let legs =
    compile_ok galar_route_2 ~from_node:"leon_pokeballs"
      ~to_node:"magnolia_yard"
  in
  let pairs = List.map (fun (l : RC.leg) -> (l.from_node, l.to_node)) legs in
  assert_that pairs
    (equal_to
       [
         ("leon_pokeballs", "lower_hedge_bend");
         ("lower_hedge_bend", "youngster_jake");
         ("youngster_jake", "upper_fence_corner");
         ("upper_fence_corner", "magnolia_yard");
       ]);
  (* Leg 2: youngster_jake (165, 220) -> upper_fence_corner (165, 130) is due
     north (0 deg) with Right wall_slide (+12 deg) => 12 deg. *)
  let leg_north = List.nth legs 2 in
  assert_that leg_north.heading_deg (near 12.0);
  assert_that leg_north.wall_slide (equal_to ~printer:show_wall_slide M.Right);
  assert_that leg_north.stop (equal_to ~printer:show_stop_mode M.Wall);
  assert_that leg_north.grass (equal_to true);
  assert_that leg_north.expected_distance (near 90.0);
  (* Duration: 90 / 42 * 1000 * 1.5 = 3214.28 -> 3214 ms. *)
  assert_that leg_north.duration_ms (equal_to 3214)

let test_reverse_galar_route_2_flips_wall_slide _ =
  let legs =
    compile_ok galar_route_2 ~from_node:"magnolia_yard"
      ~to_node:"wedgehurst_bridge"
  in
  let pairs = List.map (fun (l : RC.leg) -> (l.from_node, l.to_node)) legs in
  assert_that pairs
    (equal_to
       [
         ("magnolia_yard", "upper_fence_corner");
         ("upper_fence_corner", "youngster_jake");
         ("youngster_jake", "lower_hedge_bend");
         ("lower_hedge_bend", "leon_pokeballs");
         ("leon_pokeballs", "wedgehurst_bridge");
       ]);
  (* upper_fence_corner -> youngster_jake: due south (180 deg). Forward had
     wall_slide = Right with no reverse override, so reverse auto-flips to Left
     (-12 deg) => 168 deg. *)
  let leg_south = List.nth legs 1 in
  assert_that leg_south.wall_slide (equal_to ~printer:show_wall_slide M.Left);
  assert_that leg_south.heading_deg (near 168.0);
  (* lower_hedge_bend -> leon_pokeballs: forward had wall_slide = Left with no
     reverse override, so reverse auto-flips to Right. *)
  let leg_hedge_back = List.nth legs 3 in
  assert_that leg_hedge_back.wall_slide
    (equal_to ~printer:show_wall_slide M.Right);
  (* leon_pokeballs -> wedgehurst_bridge: explicit reverse override stop=Door,
     due south (180 deg). *)
  let leg_bridge = List.nth legs 4 in
  assert_that leg_bridge.stop (equal_to ~printer:show_stop_mode M.Door);
  assert_that leg_bridge.heading_deg (near 180.0)

let test_non_reversible_edge_respected _ =
  let map =
    parse_ok
      {|{
        "format": "gamepilot-waypoint-map/1",
        "game": "swsh",
        "area": "ledge_test",
        "units_per_sec": 50.0,
        "nodes": {
          "top":    { "pos": [0, 0], "kind": "corner" },
          "bottom": { "pos": [0, 100], "kind": "corner" }
        },
        "edges": [
          { "from": "top", "to": "bottom", "reversible": false }
        ]
      }|}
  in
  let fwd = compile_ok map ~from_node:"top" ~to_node:"bottom" in
  assert_that (List.length fwd) (equal_to 1);
  assert_that (List.hd fwd).heading_deg (near 180.0);
  assert_that (List.hd fwd).duration_ms (equal_to 2000);
  assert_that (RC.compile map ~from_node:"bottom" ~to_node:"top") is_error

let test_camera_yaw_heading_override_and_duration_scale _ =
  let map =
    parse_ok
      {|{
        "format": "gamepilot-waypoint-map/1",
        "game": "swsh",
        "area": "camera_test",
        "units_per_sec": 20.0,
        "camera_yaw_deg": 30.0,
        "nodes": {
          "a": { "pos": [0, 100], "kind": "spawn" },
          "b": { "pos": [0, 0],   "kind": "corner" },
          "c": { "pos": [40, 0],  "kind": "landmark" }
        },
        "edges": [
          { "from": "a", "to": "b", "stop": "time", "duration_scale": 1.25 },
          { "from": "b", "to": "c", "stop": "time", "heading_override": 75.5 }
        ]
      }|}
  in
  let legs = compile_ok map ~from_node:"a" ~to_node:"c" in
  assert_that (List.length legs) (equal_to 2);
  (* a -> b: due north (0 deg) - 30 deg camera yaw = 330 deg;
     duration = 100 / 20 * 1000 * 1.25 = 6250 ms (exact, stop = Time). *)
  let l0 = List.nth legs 0 in
  assert_that l0.heading_deg (near 330.0);
  assert_that l0.duration_ms (equal_to 6250);
  (* b -> c: heading_override = 75.5 bypasses base heading (90) and yaw (30). *)
  let l1 = List.nth legs 1 in
  assert_that l1.heading_deg (near 75.5);
  assert_that l1.duration_ms (equal_to 2000)

let test_dijkstra_prefers_shortest_weighted_path _ =
  let map =
    parse_ok
      {|{
        "format": "gamepilot-waypoint-map/1",
        "game": "swsh",
        "area": "diamond_test",
        "units_per_sec": 10.0,
        "nodes": {
          "start": { "pos": [0, 0],   "kind": "spawn" },
          "mid":   { "pos": [50, 0],  "kind": "corner" },
          "goal":  { "pos": [100, 0], "kind": "landmark" }
        },
        "edges": [
          { "from": "start", "to": "goal", "duration_scale": 2.5 },
          { "from": "start", "to": "mid",  "duration_scale": 1.0 },
          { "from": "mid",   "to": "goal", "duration_scale": 1.0 }
        ]
      }|}
  in
  let legs = compile_ok map ~from_node:"start" ~to_node:"goal" in
  let pairs = List.map (fun (l : RC.leg) -> (l.from_node, l.to_node)) legs in
  assert_that pairs (equal_to [ ("start", "mid"); ("mid", "goal") ])

let test_same_node_and_unknown_node _ =
  let empty =
    compile_ok galar_route_2 ~from_node:"leon_pokeballs"
      ~to_node:"leon_pokeballs"
  in
  assert_that empty (equal_to []);
  assert_that
    (RC.compile galar_route_2 ~from_node:"nope" ~to_node:"leon_pokeballs")
    is_error

let () =
  run_test_tt_main
    ("pokemon_waypoint_route_compiler"
    >::: [
           "cardinal headings" >:: test_cardinal_headings;
           "forward Galar Route 2" >:: test_forward_galar_route_2;
           "reverse Galar Route 2 flips wall_slide"
           >:: test_reverse_galar_route_2_flips_wall_slide;
           "non-reversible edge respected"
           >:: test_non_reversible_edge_respected;
           "camera yaw, heading override, duration scale"
           >:: test_camera_yaw_heading_override_and_duration_scale;
           "dijkstra prefers shortest weighted path"
           >:: test_dijkstra_prefers_shortest_weighted_path;
           "same node and unknown node" >:: test_same_node_and_unknown_node;
         ])
