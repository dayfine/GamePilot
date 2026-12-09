open Grid_maps
open Grid_geometry
module Pose = Pokemon_engine.Pose

let ( let* ) = Result.bind

let place_of (w : Bdsp_steps.world) (pose : Pose.observed) =
  match Connected_maps.find w.maps pose.at_map with
  | Some map -> Ok { Connected_maps.map; tile = pose.at_tile }
  | None -> Error (Printf.sprintf "map %s is not loaded" pose.at_map)

let observed_of (w : Bdsp_steps.world) (place : Connected_maps.place) faces =
  {
    Pose.at_map = (Connected_maps.map w.maps place.map).name;
    at_tile = place.tile;
    faces;
  }

let at_target (w : Bdsp_steps.world) (target : Pose.grid)
    (place : Connected_maps.place) =
  (Connected_maps.map w.maps place.map).name = target.map
  && (target.tiles = [] || List.exists (Tile_pos.equal place.tile) target.tiles)

let plan (w : Bdsp_steps.world) ~from ~facing (target : Pose.grid) =
  match Connected_maps.find w.maps target.map with
  | None -> Error (Printf.sprintf "map %s is not loaded" target.map)
  | Some _ -> (
      match
        Grid_planning.Leg_planner.plan ~costs:Bdsp_steps.leg_costs
          (Bdsp_steps.model w) ~start:from ~start_facing:facing
          ~at_goal:(at_target w target) ~goal_facing:target.facing
      with
      | Some legs -> Ok legs
      | None -> Error ("no walk reaches " ^ Pose.grid_to_string target))

let place_text w (p : Connected_maps.place) =
  Pose.observed_to_string (observed_of w p None)

let no_step w direction from =
  Error
    (Printf.sprintf "no step %s from %s" (Direction.name direction)
       (place_text w from))

(* [tiles] presses toward [direction]: each press, last first, and where the
   last left the player. *)
let rec presses w from direction tiles acc =
  if tiles = 0 then Ok (acc, from)
  else
    match Bdsp_steps.press w from direction with
    | None -> no_step w direction from
    | Some (s : Connected_maps.place Grid_planning.Leg.step) ->
        presses w s.next direction (tiles - 1) ((direction, s) :: acc)

let leg_legs w from ({ direction; tiles } : Pokemon_engine.Pokemon_action.leg) =
  if tiles < 1 then
    Error
      (Printf.sprintf "a leg %s of %d tiles" (Direction.name direction) tiles)
  else
    let* steps, at = presses w from direction tiles [] in
    let held_at = Bdsp_steps.held_at w in
    Ok (Grid_planning.Leg.join ~held_at from (List.rev steps), at)

let plan_legs w ~from legs =
  let rec go at acc = function
    | [] -> Ok (List.concat (List.rev acc))
    | leg :: rest ->
        let* walk, at = leg_legs w at leg in
        go at (walk :: acc) rest
  in
  go from [] legs
