(* Unit tests for Grid_pose_routes: a plan's [legs] and [route] events planned
   with a toy step model on one open room, 4 tiles wide and 3 high, whose
   presses walk one tile and stop at its edges. *)

open OUnit2
open Matchers
open Grid_maps
open Grid_geometry
module Leg = Grid_planning.Leg
module Pose = Pokemon_engine.Pose

let room =
  Result.get_ok
    (Map_file.of_string ~source_name:"Room"
       {|{"name": "Room", "source": {"decomp_file": "f", "revision": "r", "date": "d"},
          "tiles": ["....", "....", "...."]}|})

let maps = Connected_maps.create [ room ]
let at x y : Connected_maps.place = { map = 0; tile = { x; y } }
let inside (t : Tile_pos.t) = t.x >= 0 && t.x < 4 && t.y >= 0 && t.y < 3

(* A press walks one tile unless it would leave the room; holding into an
   edge keeps the player there. *)
let model =
  Grid_planning.Step_model.simple ~compare_state:Connected_maps.compare_place
    ~press:(fun (p : Connected_maps.place) d ->
      let tile = Tile_pos.next p.tile d in
      if inside tile then Some (Leg.plain_step { p with tile } d) else None)
    ~held_at:(fun (p : Connected_maps.place) d ->
      not (inside (Tile_pos.next p.tile d)))

(* A leg as what it does: its way, how many tiles, and where it ends. *)
type leg_shape = Direction.t * int * Tile_pos.t

let show_shape ((d, n, t) : leg_shape) =
  Printf.sprintf "%s %d to %s" (Direction.name d) n (Tile_pos.to_string t)

let show_shapes l = String.concat "; " (List.map show_shape l)

let shape (l : Connected_maps.place Leg.t) : leg_shape =
  let tiles = match l.kind with Walk { tiles; _ } -> tiles | _ -> 0 in
  (l.direction, tiles, l.finish.tile)

let shapes_are expected legs =
  assert_that (List.map shape legs) (equal_to ~printer:show_shapes expected)

let leg direction tiles : Pokemon_engine.Pokemon_action.leg =
  { direction; tiles }

(* Two plan legs the same way stay two walk legs. *)
let test_legs_kept_apart _ =
  assert_that
    (Grid_pose_routes.Fixed_legs.plan model ~from:(at 0 0)
       [ leg East 2; leg East 1; leg South 2 ])
    (is_ok_and_holds
       (shapes_are
          [
            (East, 2, { x = 2; y = 0 });
            (East, 1, { x = 3; y = 0 });
            (South, 2, { x = 3; y = 2 });
          ]))

let test_leg_off_the_room _ =
  assert_that
    (Grid_pose_routes.Fixed_legs.plan model ~from:(at 0 0) [ leg North 1 ])
    (is_error_and_holds (equal_to ~printer:Fun.id "no step north from (0, 0)"))

let test_leg_of_no_tiles _ =
  assert_that
    (Grid_pose_routes.Fixed_legs.plan model ~from:(at 0 0) [ leg East 0 ])
    (is_error_and_holds (equal_to ~printer:Fun.id "a leg east of 0 tiles"))

let target ?(map = "Room") tiles : Pose.grid = { map; tiles; facing = None }

let test_route_reaches_target _ =
  let legs =
    Grid_pose_routes.Pose_route.plan maps model ~from:(at 0 0) ~facing:None
      (target [ { x = 3; y = 0 } ])
  in
  assert_that
    (Result.map (fun l -> (List.rev l |> List.hd).Leg.finish) legs)
    (is_ok_and_holds
       (equal_to
          ~printer:(fun (p : Connected_maps.place) -> Tile_pos.to_string p.tile)
          (at 3 0)))

let test_route_to_unloaded_map _ =
  assert_that
    (Grid_pose_routes.Pose_route.plan maps model ~from:(at 0 0) ~facing:None
       (target ~map:"Cave" []))
    (is_error_and_holds (equal_to ~printer:Fun.id "map Cave is not loaded"))

let test_place_of_observed _ =
  let observed : Pose.observed =
    { at_map = "Room"; at_tile = { x = 1; y = 2 }; faces = None }
  in
  assert_that
    (Grid_pose_routes.Pose_route.place_of maps observed)
    (is_ok_and_holds
       (equal_to
          ~printer:(fun (p : Connected_maps.place) -> Tile_pos.to_string p.tile)
          (at 1 2)))

let test_at_target_any_tile _ =
  assert_that
    (Grid_pose_routes.Pose_route.at_target maps (target []) (at 2 1))
    (equal_to ~printer:string_of_bool true)

let () =
  run_test_tt_main
    ("pose_routes"
    >::: [
           "legs kept apart" >:: test_legs_kept_apart;
           "leg off the room" >:: test_leg_off_the_room;
           "leg of no tiles" >:: test_leg_of_no_tiles;
           "route reaches target" >:: test_route_reaches_target;
           "route to unloaded map" >:: test_route_to_unloaded_map;
           "place of observed" >:: test_place_of_observed;
           "at target any tile" >:: test_at_target_any_tile;
         ])
