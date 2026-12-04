(* Offline verification tests for SwSh waypoint-graph maps
   (galar_route_2.json, wedgehurst.json, slippery_slope.json): decoding,
   forward and reverse route compilation, compass quadrants, automatic
   wall_slide flips, and SVG rendering. *)

open OUnit2
open Matchers
module W = Pokemon_waypoint.Waypoint_map
module Decode = Pokemon_waypoint.Decode
module Compiler = Pokemon_waypoint.Route_compiler
module Svg = Pokemon_waypoint.Svg_plot

let load_map filename =
  match Decode.of_file ("../" ^ filename) with
  | Ok map -> map
  | Error msg -> assert_failure ("failed to decode " ^ filename ^ ": " ^ msg)

let compile_route map ~from_node ~to_node =
  match Compiler.compile map ~from_node ~to_node with
  | Ok legs -> legs
  | Error msg ->
      assert_failure
        (Printf.sprintf "failed to compile %s -> %s in %s: %s" from_node to_node
           map.W.area msg)

let has_substring sub =
  matching ~msg:("contains " ^ sub)
    (fun s -> if Strings.Contains.substring s sub then Some true else None)
    (equal_to true)

let is_north =
  matching ~msg:"north quadrant [315, 360) U [0, 45]"
    (fun deg -> if deg >= 315.0 || deg <= 45.0 then Some true else None)
    (equal_to true)

let is_east =
  matching ~msg:"east quadrant (45, 135)"
    (fun deg -> if deg > 45.0 && deg < 135.0 then Some true else None)
    (equal_to true)

let is_south =
  matching ~msg:"south quadrant [135, 225]"
    (fun deg -> if deg >= 135.0 && deg <= 225.0 then Some true else None)
    (equal_to true)

let is_west =
  matching ~msg:"west quadrant (225, 315)"
    (fun deg -> if deg > 225.0 && deg < 315.0 then Some true else None)
    (equal_to true)

let find_leg legs ~from_node ~to_node =
  match
    List.find_opt
      (fun (l : Compiler.leg) ->
        String.equal l.from_node from_node && String.equal l.to_node to_node)
      legs
  with
  | Some l -> l
  | None ->
      assert_failure (Printf.sprintf "missing leg %s -> %s" from_node to_node)

let assert_svg_valid ~route map =
  let svg = Svg.render ~route map in
  assert_that svg (has_substring "<svg");
  assert_that svg (has_substring "</svg>");
  assert_that svg (has_substring map.W.area);
  List.iter
    (fun (l : Compiler.leg) ->
      assert_that svg (has_substring l.from_node);
      assert_that svg (has_substring l.to_node))
    route

let test_galar_route_2_forward_and_reverse _ =
  let map = load_map "galar_route_2.json" in
  assert_that map.W.game (equal_to "swsh");
  assert_that map.W.area (equal_to "galar_route_2");
  let fwd =
    compile_route map ~from_node:"leon_pokeballs" ~to_node:"magnolia_yard"
  in
  assert_that (List.length fwd) (equal_to ~printer:string_of_int 6);
  let l_south =
    find_leg fwd ~from_node:"leon_pokeballs" ~to_node:"south_bend"
  in
  let l_jake = find_leg fwd ~from_node:"south_bend" ~to_node:"youngster_jake" in
  let l_lauren =
    find_leg fwd ~from_node:"pokeball_bend" ~to_node:"lass_lauren_bend"
  in
  let l_yard =
    find_leg fwd ~from_node:"magnolia_bridge_south" ~to_node:"magnolia_yard"
  in
  assert_that l_south.heading_deg is_east;
  assert_that l_south.wall_slide (equal_to W.Right);
  assert_that l_south.stop (equal_to W.Wall);
  assert_that l_south.grass (equal_to true);
  assert_that l_jake.heading_deg is_north;
  assert_that l_jake.wall_slide (equal_to W.Right);
  assert_that l_jake.stop (equal_to W.Trainer_pan);
  assert_that l_lauren.wall_slide (equal_to W.Left);
  assert_that l_lauren.stop (equal_to W.Wall);
  assert_that l_yard.heading_deg is_north;
  assert_that l_yard.stop (equal_to W.Dialog);
  assert_svg_valid ~route:fwd map;
  let rev =
    compile_route map ~from_node:"magnolia_yard" ~to_node:"wedgehurst_bridge"
  in
  assert_that (List.length rev) (equal_to ~printer:string_of_int 7);
  let r_yard =
    find_leg rev ~from_node:"magnolia_yard" ~to_node:"magnolia_bridge_south"
  in
  let r_lauren =
    find_leg rev ~from_node:"lass_lauren_bend" ~to_node:"pokeball_bend"
  in
  let r_jake = find_leg rev ~from_node:"youngster_jake" ~to_node:"south_bend" in
  let r_south =
    find_leg rev ~from_node:"south_bend" ~to_node:"leon_pokeballs"
  in
  let r_bridge =
    find_leg rev ~from_node:"leon_pokeballs" ~to_node:"wedgehurst_bridge"
  in
  assert_that r_yard.heading_deg is_south;
  assert_that r_lauren.heading_deg is_west;
  (* Wall slides flip automatically on reverse traversal. *)
  assert_that r_lauren.wall_slide (equal_to W.Right);
  assert_that r_lauren.stop (equal_to W.Wall);
  assert_that r_jake.heading_deg is_south;
  assert_that r_jake.wall_slide (equal_to W.Left);
  assert_that r_jake.stop (equal_to W.Wall);
  assert_that r_south.heading_deg is_west;
  assert_that r_south.wall_slide (equal_to W.Left);
  assert_that r_bridge.heading_deg is_west;
  assert_that r_bridge.stop (equal_to W.Door);
  assert_svg_valid ~route:rev map

let test_wedgehurst_routes _ =
  let map = load_map "wedgehurst.json" in
  assert_that map.W.game (equal_to "swsh");
  assert_that map.W.area (equal_to "wedgehurst");
  (* 01.16: Route 2 bridge -> Wedgehurst Station *)
  let to_station =
    compile_route map ~from_node:"route2_bridge" ~to_node:"wedgehurst_station"
  in
  assert_that (List.length to_station) (equal_to ~printer:string_of_int 4);
  let s_west =
    find_leg to_station ~from_node:"route2_bridge" ~to_node:"main_street_north"
  in
  let s_down =
    find_leg to_station ~from_node:"main_street_north"
      ~to_node:"pokecenter_junction"
  in
  let s_door =
    find_leg to_station ~from_node:"main_street_south"
      ~to_node:"wedgehurst_station"
  in
  assert_that s_west.heading_deg is_west;
  assert_that s_west.stop (equal_to W.Wall);
  assert_that s_down.heading_deg is_south;
  assert_that s_down.wall_slide (equal_to W.Right);
  assert_that s_door.heading_deg is_west;
  assert_that s_door.stop (equal_to W.Door);
  assert_svg_valid ~route:to_station map;
  (* 01.12: Pokemon Center door -> Route 2 bridge *)
  let to_route2 =
    compile_route map ~from_node:"pokecenter_door" ~to_node:"route2_bridge"
  in
  assert_that (List.length to_route2) (equal_to ~printer:string_of_int 3);
  let r_out =
    find_leg to_route2 ~from_node:"pokecenter_door"
      ~to_node:"pokecenter_junction"
  in
  let r_up =
    find_leg to_route2 ~from_node:"pokecenter_junction"
      ~to_node:"main_street_north"
  in
  let r_bridge =
    find_leg to_route2 ~from_node:"main_street_north" ~to_node:"route2_bridge"
  in
  assert_that r_out.heading_deg is_west;
  assert_that r_up.heading_deg is_north;
  assert_that r_up.wall_slide (equal_to W.Left);
  assert_that r_up.stop (equal_to W.Wall);
  assert_that r_bridge.heading_deg is_east;
  assert_that r_bridge.stop (equal_to W.Door);
  assert_svg_valid ~route:to_route2 map;
  (* 01.10: Route 1 bridge -> Lab door (a [walk_route]) *)
  let to_lab =
    compile_route map ~from_node:"route1_bridge" ~to_node:"lab_door"
  in
  assert_that
    (List.map (fun (l : Compiler.leg) -> (l.from_node, l.to_node)) to_lab)
    (equal_to
       [
         ("route1_bridge", "main_street_south");
         ("main_street_south", "lab_door");
       ]);
  let l_plaza =
    find_leg to_lab ~from_node:"route1_bridge" ~to_node:"main_street_south"
  in
  let l_lab =
    find_leg to_lab ~from_node:"main_street_south" ~to_node:"lab_door"
  in
  assert_that l_plaza.heading_deg is_north;
  assert_that l_plaza.stop (equal_to W.Time);
  assert_that l_lab.heading_deg is_east;
  assert_that l_lab.stop (equal_to W.Door);
  assert_that
    (List.exists (fun (l : Compiler.leg) -> l.grass) to_lab)
    (equal_to false);
  (* 01.10 localizes at Route 1's west-wall corner, then crosses the bridge. *)
  let from_corner =
    compile_route map ~from_node:"route1_west_corner" ~to_node:"lab_door"
  in
  assert_that
    (List.map (fun (l : Compiler.leg) -> l.to_node) from_corner)
    (equal_to
       [
         "route1_bridge_south"; "route1_bridge"; "main_street_south"; "lab_door";
       ]);
  let l_step =
    find_leg from_corner ~from_node:"route1_west_corner"
      ~to_node:"route1_bridge_south"
  in
  let l_bridge =
    find_leg from_corner ~from_node:"route1_bridge_south"
      ~to_node:"route1_bridge"
  in
  assert_that l_step.heading_deg is_east;
  assert_that l_bridge.heading_deg is_north

let test_slippery_slope_routes _ =
  let map = load_map "slippery_slope.json" in
  assert_that map.W.game (equal_to "swsh");
  assert_that map.W.area (equal_to "slippery_slope");
  let fwd =
    compile_route map ~from_node:"crown_tundra_station"
      ~to_node:"max_lair_entrance"
  in
  assert_that (List.length fwd) (equal_to ~printer:string_of_int 3);
  let l_peony =
    find_leg fwd ~from_node:"crown_tundra_station" ~to_node:"peony_spot"
  in
  let l_wall = find_leg fwd ~from_node:"peony_spot" ~to_node:"east_wall_mid" in
  let l_lair =
    find_leg fwd ~from_node:"east_wall_mid" ~to_node:"max_lair_entrance"
  in
  assert_that l_peony.heading_deg is_south;
  assert_that l_peony.stop (equal_to W.Dialog);
  assert_that l_wall.heading_deg is_east;
  assert_that l_wall.stop (equal_to W.Wall);
  assert_that l_wall.grass (equal_to true);
  assert_that l_lair.heading_deg is_south;
  assert_that l_lair.wall_slide (equal_to W.Left);
  assert_that l_lair.stop (equal_to W.Door);
  assert_svg_valid ~route:fwd map;
  let rev =
    compile_route map ~from_node:"max_lair_entrance"
      ~to_node:"crown_tundra_station"
  in
  assert_that (List.length rev) (equal_to ~printer:string_of_int 3);
  let r_north =
    find_leg rev ~from_node:"max_lair_entrance" ~to_node:"east_wall_mid"
  in
  assert_that r_north.heading_deg is_north;
  assert_that r_north.wall_slide (equal_to W.Right);
  assert_svg_valid ~route:rev map

let suite =
  "SwSh.Waypoint_maps"
  >::: [
         "galar_route_2 forward and reverse"
         >:: test_galar_route_2_forward_and_reverse;
         "wedgehurst routes" >:: test_wedgehurst_routes;
         "slippery_slope routes" >:: test_slippery_slope_routes;
       ]

let () = run_test_tt_main suite
