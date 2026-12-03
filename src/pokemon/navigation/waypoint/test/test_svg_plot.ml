open OUnit2
open Matchers
module Decode = Pokemon_waypoint.Decode
module RC = Pokemon_waypoint.Route_compiler
module Svg_plot = Pokemon_waypoint.Svg_plot

let contains ~sub s =
  let sub_len = String.length sub in
  let s_len = String.length s in
  let rec loop i =
    if i + sub_len > s_len then false
    else if String.sub s i sub_len = sub then true
    else loop (i + 1)
  in
  loop 0

let parse_ok json =
  match Decode.of_string json with
  | Ok m -> m
  | Error msg -> assert_failure ("unexpected decode error: " ^ msg)

let test_svg_plot_renders_map_and_route _ =
  let map =
    parse_ok
      {|{
        "format": "gamepilot-waypoint-map/1",
        "game": "swsh",
        "area": "galar_route_2",
        "units_per_sec": 42.0,
        "nodes": {
          "leon_pokeballs":   { "pos": [100, 340], "kind": "cutscene" },
          "lower_hedge_bend": { "pos": [105, 250], "kind": "corner" }
        },
        "edges": [
          { "from": "leon_pokeballs", "to": "lower_hedge_bend",
            "wall_slide": "left", "stop": "wall", "grass": true }
        ]
      }|}
  in
  let route =
    match
      RC.compile map ~from_node:"leon_pokeballs" ~to_node:"lower_hedge_bend"
    with
    | Ok r -> r
    | Error msg -> assert_failure msg
  in
  let svg = Svg_plot.render ~route map in
  assert_that (String.starts_with ~prefix:"<svg " svg) (equal_to true);
  assert_that (String.ends_with ~suffix:"</svg>\n" svg) (equal_to true);
  assert_that (contains ~sub:"swsh / galar_route_2" svg) (equal_to true);
  assert_that (contains ~sub:"leon_pokeballs" svg) (equal_to true);
  assert_that (contains ~sub:"lower_hedge_bend" svg) (equal_to true);
  assert_that (contains ~sub:"url(#arrow-route)" svg) (equal_to true)

let test_svg_plot_empty_map_and_xml_escaping _ =
  let map =
    parse_ok
      {|{
        "format": "gamepilot-waypoint-map/1",
        "game": "swsh",
        "area": "a&b<c>",
        "units_per_sec": 10.0,
        "nodes": {},
        "edges": []
      }|}
  in
  let svg = Svg_plot.render map in
  assert_that (String.starts_with ~prefix:"<svg " svg) (equal_to true);
  assert_that (contains ~sub:"a&amp;b&lt;c&gt;" svg) (equal_to true)

let () =
  run_test_tt_main
    ("pokemon_waypoint_svg_plot"
    >::: [
           "renders map and route" >:: test_svg_plot_renders_map_and_route;
           "empty map and xml escaping"
           >:: test_svg_plot_empty_map_and_xml_escaping;
         ])
