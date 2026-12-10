open Grid_maps
module R = Grid_pose_routes.Pose_route

let place_of (w : Frlg_steps.world) pose = R.place_of w.maps pose

let observed_of (w : Frlg_steps.world) place faces =
  R.observed_of w.maps place faces

let at_target (w : Frlg_steps.world) target place =
  R.at_target w.maps target place

let plan (w : Frlg_steps.world) ~from ~facing target =
  R.plan w.maps (Frlg_steps.model w) ~from ~facing target

(* Outdoor maps where Fly works that have no map-edge connections of their own. *)
let isolated_outdoor_maps =
  [ "FourIsland"; "MtEmber_Exterior"; "MtEmber_Summit" ]

let map_is_outdoors (map : Map_data.t) =
  map.connections <> [] || List.mem map.name isolated_outdoor_maps

let is_outdoors (w : Frlg_steps.world) name =
  match Connected_maps.find w.maps name with
  | Some i -> map_is_outdoors (Connected_maps.map w.maps i)
  | None -> false

let pose_matches w (declared : Pokemon_engine.Pose.t)
    (observed : Pokemon_engine.Pose.observed) =
  match declared with
  | Anywhere Outdoors -> is_outdoors w observed.at_map
  | Grid _ | Zone _ -> Pokemon_engine.Pose.matches declared observed

let plan_outdoors (w : Frlg_steps.world) ~from ~facing =
  let at_goal (place : Connected_maps.place) =
    map_is_outdoors (Connected_maps.map w.maps place.map)
  in
  match
    Grid_planning.Leg_planner.plan (Frlg_steps.model w) ~start:from
      ~start_facing:facing ~at_goal ~goal_facing:None
  with
  | Some legs -> Ok legs
  | None -> Error "no walk reaches outdoors"
