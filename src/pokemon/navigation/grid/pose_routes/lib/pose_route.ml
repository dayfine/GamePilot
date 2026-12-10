open Grid_maps
open Grid_geometry
module Pose = Pokemon_engine.Pose

let place_of maps (pose : Pose.observed) =
  match Connected_maps.find maps pose.at_map with
  | Some map -> Ok { Connected_maps.map; tile = pose.at_tile }
  | None -> Error (Printf.sprintf "map %s is not loaded" pose.at_map)

let observed_of maps (place : Connected_maps.place) faces =
  {
    Pose.at_map = (Connected_maps.map maps place.map).name;
    at_tile = place.tile;
    faces;
  }

let at_target maps (target : Pose.grid) (place : Connected_maps.place) =
  (Connected_maps.map maps place.map).name = target.map
  && (target.tiles = [] || List.exists (Tile_pos.equal place.tile) target.tiles)

let plan ?costs maps model ~from ~facing (target : Pose.grid) =
  match Connected_maps.find maps target.map with
  | None -> Error (Printf.sprintf "map %s is not loaded" target.map)
  | Some _ -> (
      match
        Grid_planning.Leg_planner.plan ?costs model ~start:from
          ~start_facing:facing ~at_goal:(at_target maps target)
          ~goal_facing:target.facing
      with
      | Some legs -> Ok legs
      | None -> Error ("no walk reaches " ^ Pose.grid_to_string target))
