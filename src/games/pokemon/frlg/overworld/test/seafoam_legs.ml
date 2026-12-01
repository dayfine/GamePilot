(* The Seafoam Islands world of the seafoam tests, and matchers over the legs
   a walk is planned in, every leg checked for its kind, way, warp, the
   player's facing after it and where it ends. *)

open OUnit2
open Matchers
open Grid_geometry
open Grid_planning
open Frlg_overworld_fixtures
open Frlg_world
module Route_target = Frlg_overworld.Route_target

let maps =
  [
    "SeafoamIslands_1F";
    "SeafoamIslands_B1F";
    "SeafoamIslands_B2F";
    "SeafoamIslands_B3F";
    "SeafoamIslands_B4F";
    "Route20";
  ]

(* Every Seafoam floor, no boulder pushed yet. *)
let fresh = mgba_world maps

(* The world of a route that opts in to dropping through holes
   ([avoid_holes: false]); a walk keeps off them otherwise. *)
let dropping w = Frlg_overworld.Frlg_steps.with_avoid_holes w ~avoid_holes:false

let target ?facing map tiles : Pokemon_engine.Pose.grid =
  { map; tiles = List.map (fun (x, y) -> { Tile_pos.x; y }) tiles; facing }

let is_at map (x, y) =
  equal_to ~printer:(place_text fresh) (place fresh map x y)

let direction d = equal_to ~printer:Direction.name d

let kind_text : Leg.kind -> string = function
  | Walk { tiles; to_wall } ->
      Printf.sprintf "walk %d%s" tiles (if to_wall then " (to wall)" else "")
  | Face -> "face"
  | Special_step _ -> "special step"

(* A leg held [tiles] [d] (to the wall, through a warp) to [map]'s [(x, y)],
   the player then facing [d] (or [facing_after]). *)
let walks ?(to_wall = false) ?(warps = false) ?facing_after d tiles map xy =
  let facing_after = Option.value facing_after ~default:d in
  all_of
    [
      field
        (fun (l : _ Leg.t) -> l.kind)
        (equal_to ~printer:kind_text (Leg.Walk { tiles; to_wall }));
      field (fun (l : _ Leg.t) -> l.direction) (direction d);
      field
        (fun (l : _ Leg.t) -> l.warps)
        (equal_to ~printer:string_of_bool warps);
      field (fun (l : _ Leg.t) -> l.facing_after) (direction facing_after);
      field (fun (l : _ Leg.t) -> l.finish) (is_at map xy);
    ]

(* A turn on the spot at [map]'s [(x, y)] to face [d]. *)
let faces d map xy =
  all_of
    [
      field (fun (l : _ Leg.t) -> l.kind) (equal_to ~printer:kind_text Leg.Face);
      field (fun (l : _ Leg.t) -> l.facing_after) (direction d);
      field (fun (l : _ Leg.t) -> l.finish) (is_at map xy);
    ]

(* The walk planned on [w] from [from] to [goal] is [legs], in order. *)
let plan_case name w ~from goal legs =
  name >:: fun _ ->
  assert_that
    (Route_target.plan w ~from ~facing:None goal)
    (is_ok_and_holds (elements_are legs))
