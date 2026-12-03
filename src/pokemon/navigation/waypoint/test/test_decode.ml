open OUnit2
open Matchers
module M = Pokemon_waypoint.Waypoint_map
module Decode = Pokemon_waypoint.Decode

type node_kind = M.node_kind =
  | Spawn
  | Door
  | Corner
  | Cutscene
  | Trainer
  | Landmark
[@@deriving show]

type stop_mode = M.stop_mode = Wall | Dialog | Door | Trainer_pan | Time
[@@deriving show]

type wall_slide = M.wall_slide = Left | Right | None [@@deriving show]

let eps = 1e-6
let near want = float_equal ~epsilon:eps want

let galar_route_2_json =
  {|{
    "format": "gamepilot-waypoint-map/1",
    "game": "swsh",
    "area": "galar_route_2",
    "units_per_sec": 42.0,
    "camera_yaw_deg": 0.0,
    "reference_source": "Galar Route 2 top-down schematic (north-up)",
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

let test_decode_galar_route_2 _ =
  match Decode.of_string galar_route_2_json with
  | Error msg -> assert_failure ("expected Ok, got Error: " ^ msg)
  | Ok map ->
      assert_that map.format (equal_to M.format_id);
      assert_that map.game (equal_to "swsh");
      assert_that map.area (equal_to "galar_route_2");
      assert_that map.units_per_sec (near 42.0);
      assert_that map.camera_yaw_deg (near 0.0);
      assert_that map.reference_source
        (is_some_and (equal_to "Galar Route 2 top-down schematic (north-up)"));
      assert_that (List.length map.nodes) (equal_to 6);
      assert_that (List.length map.edges) (equal_to 5);
      let first_edge = List.hd map.edges in
      assert_that first_edge.from_node (equal_to "wedgehurst_bridge");
      assert_that first_edge.to_node (equal_to "leon_pokeballs");
      assert_that first_edge.reversible (equal_to true);
      assert_that first_edge.stop (equal_to ~printer:show_stop_mode M.Dialog);
      assert_that first_edge.wall_slide
        (equal_to ~printer:show_wall_slide M.None);
      assert_that first_edge.grass (equal_to false);
      assert_that first_edge.duration_scale (near 1.0)

let test_rejects_bad_format _ =
  let json =
    {|{
      "format": "gamepilot-waypoint-map/99",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {},
      "edges": []
    }|}
  in
  assert_that (Decode.of_string json) is_error

let test_rejects_dangling_edge _ =
  let json =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [0, 0], "kind": "spawn" }
      },
      "edges": [
        { "from": "a", "to": "missing" }
      ]
    }|}
  in
  assert_that (Decode.of_string json) is_error

let test_rejects_duplicate_node_ids _ =
  let json =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [0, 0], "kind": "spawn" },
        "a": { "pos": [10, 0], "kind": "corner" }
      },
      "edges": []
    }|}
  in
  assert_that (Decode.of_string json) is_error

let test_rejects_non_positive_scalars _ =
  let zero_ups =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 0.0,
      "nodes": {},
      "edges": []
    }|}
  in
  let neg_scale =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [0, 0], "kind": "spawn" },
        "b": { "pos": [10, 0], "kind": "corner" }
      },
      "edges": [
        { "from": "a", "to": "b", "duration_scale": -0.5 }
      ]
    }|}
  in
  assert_that (Decode.of_string zero_ups) is_error;
  assert_that (Decode.of_string neg_scale) is_error

let test_zero_length_edge_validation _ =
  let no_override =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [5, 5], "kind": "spawn" },
        "b": { "pos": [5, 5], "kind": "door" }
      },
      "edges": [
        { "from": "a", "to": "b", "reversible": false }
      ]
    }|}
  in
  let one_way_with_override =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [5, 5], "kind": "spawn" },
        "b": { "pos": [5, 5], "kind": "door" }
      },
      "edges": [
        { "from": "a", "to": "b", "reversible": false, "heading_override": 90.0 }
      ]
    }|}
  in
  let rev_missing_override =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [5, 5], "kind": "spawn" },
        "b": { "pos": [5, 5], "kind": "door" }
      },
      "edges": [
        { "from": "a", "to": "b", "heading_override": 90.0 }
      ]
    }|}
  in
  let rev_both_overrides =
    {|{
      "format": "gamepilot-waypoint-map/1",
      "game": "swsh",
      "area": "test",
      "units_per_sec": 10.0,
      "nodes": {
        "a": { "pos": [5, 5], "kind": "spawn" },
        "b": { "pos": [5, 5], "kind": "door" }
      },
      "edges": [
        { "from": "a", "to": "b", "heading_override": 90.0,
          "reverse": { "heading_override": 270.0 } }
      ]
    }|}
  in
  assert_that (Decode.of_string no_override) is_error;
  assert_that (Decode.of_string one_way_with_override) is_ok;
  assert_that (Decode.of_string rev_missing_override) is_error;
  assert_that (Decode.of_string rev_both_overrides) is_ok

let () =
  run_test_tt_main
    ("pokemon_waypoint_decode"
    >::: [
           "decode Galar Route 2 example" >:: test_decode_galar_route_2;
           "rejects bad format" >:: test_rejects_bad_format;
           "rejects dangling edge" >:: test_rejects_dangling_edge;
           "rejects duplicate node ids" >:: test_rejects_duplicate_node_ids;
           "rejects non-positive scalars" >:: test_rejects_non_positive_scalars;
           "zero-length edge validation" >:: test_zero_length_edge_validation;
         ])
