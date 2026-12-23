(* The save stands one tile south of the gate's middle trigger tile
   (pokefirered FuchsiaCity_SafariZone_Entrance: triggers at (3..5, 3)), facing
   up. The dialog is YES to 500 money, then the 30 Safari Balls; the Japanese
   dialog has one line more. The entrance script warps the player to
   SafariZone_Center (26, 30). *)

(* The walk is planned with Route_target (tall grass avoided wherever the maps
   let it, since a wild battle on the way spoils the target) and each leg held
   as Route_legs times it at FireRed's walking speed. North and West surf
   across the center pond as the fork does: a planned walk to its shore, the
   fork's Surf presses, then a planned surf on. Every walk is far below the
   Safari Zone's 600 steps. Where it differs: the D-pad, not a tilted stick;
   English only. *)

open Grid_maps
open Grid_geometry
module Route = Frlg_rng.Safari_zone_route
module Steps = Frlg_overworld.Frlg_steps
module Legs = Frlg_overworld.Route_legs

type spot = { map : string; tile : Tile_pos.t; facing : Direction.t option }

let center_map = "SafariZone_Center"

let arrival =
  { map = center_map; tile = { x = 26; y = 30 }; facing = Some North }

let pond_shore =
  { map = center_map; tile = { x = 32; y = 19 }; facing = Some North }

let surf_water =
  { map = center_map; tile = { x = 32; y = 18 }; facing = Some North }

let grass : Route.area -> spot = function
  | Center -> { map = center_map; tile = { x = 24; y = 27 }; facing = None }
  | East ->
      { map = "SafariZone_East"; tile = { x = 30; y = 29 }; facing = None }
  | North ->
      { map = "SafariZone_North"; tile = { x = 30; y = 32 }; facing = None }
  | West ->
      { map = "SafariZone_West"; tile = { x = 15; y = 27 }; facing = None }

type step = { label : string; commands : Wire.command list; ms : int }
type t = { area : Route.area; walk : step list }
type press = { button : Wire.button; hold_ms : int; release_ms : int }

let step_of_press label p =
  {
    label;
    commands =
      [ Wire.press ~hold_ms:p.hold_ms ~cooldown_ms:p.release_ms [ p.button ] ];
    ms = p.hold_ms + p.release_ms;
  }

(* Walk up onto the trigger, five lines, the Safari Balls' fanfare, two more
   lines (the last one German and Japanese need, pressed for all), and the
   last line before the warp in: 20000 ms. *)
let entrance_presses =
  { button = Wire.Up; hold_ms = 600; release_ms = 400 }
  :: [
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 3300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 1300 };
       { button = Wire.A; hold_ms = 200; release_ms = 4800 };
     ]

let entrance =
  List.mapi
    (fun i p -> step_of_press (if i = 0 then "up" else "dialog A") p)
    entrance_presses

(* Start surfing (A facing the water, YES, its line), the fork's. *)
let surf =
  List.map (step_of_press "surf A")
    [
      { button = Wire.A; hold_ms = 200; release_ms = 1300 };
      { button = Wire.A; hold_ms = 200; release_ms = 1300 };
      { button = Wire.A; hold_ms = 200; release_ms = 3300 };
    ]

(* After a hold, the fork's gap: the last step finishes (half a tile walking)
   and the player stands still before the next press. *)
let settle_ms = 300

(* After a hold into a wall, the bump it may have just started: pokefirered's
   PlayerNotOnBikeCollide walks in place for 32 frames (536 ms) whatever is
   held. A turn tap landing on the bump's end takes a step instead of turning,
   and the walk ends one tile past the grass. *)
let wall_settle_ms = 700

(* After a hold onto a warp, the fade out, the next map's load and its fade
   in. Ours: the fork holds through the warp. *)
let warp_settle_ms = 1500
let grass_cost = 1000

let world maps =
  let w = Steps.world ~edge_stalls:false (Connected_maps.create maps) in
  { w with costs = { w.costs with grass = grass_cost } }

(* After a hold that steps off the water, the hop onto land, as the walker
   waits it (Surf_tiles.step_off_ms). *)
let release_ms w (leg : _ Grid_planning.Leg.t) ~to_wall =
  if leg.warps then warp_settle_ms
  else if Steps.on_water w leg.start && not (Steps.on_water w leg.finish) then
    Frlg_overworld.Surf_tiles.step_off_ms
  else if to_wall then wall_settle_ms
  else settle_ms

let hold_step w (leg : _ Grid_planning.Leg.t) (spec : Grid_walker.Leg_spec.t)
    ~turn_first =
  let hold_ms = Grid_walker.Leg_timing.hold_ms spec spec.tiles in
  let release_ms = release_ms w leg ~to_wall:spec.to_wall in
  let held =
    Legs.mover ~running:false leg.direction hold_ms
    |> List.map (function
         | Wire.Press p -> Wire.Press { p with cooldown_ms = release_ms }
         | c -> c)
  in
  let turn, turn_ms =
    if turn_first then (Legs.turn_tap leg.direction, Legs.turn_ms) else ([], 0)
  in
  {
    label = Grid_walker.Leg_spec.to_string spec;
    commands = turn @ held;
    ms = turn_ms + hold_ms + release_ms;
  }

let turn_step d =
  {
    label = "face " ^ Direction.name d;
    commands = Legs.turn_tap d;
    ms = Legs.turn_ms;
  }

let step_of w ~facing (leg : _ Grid_planning.Leg.t) =
  match Legs.move_of w Legs.Walking ~facing leg with
  | Ok (Hold { spec; turn_first; _ }) -> Ok (hold_step w leg spec ~turn_first)
  | Ok (Turn d) -> Ok (turn_step d)
  | Ok (Tap_steps _) -> Error "a Safari Zone leg is tapped, not held"
  | Error e -> Error e

let place_of (w : Steps.world) (s : spot) =
  match Connected_maps.find w.maps s.map with
  | Some map -> Ok { Connected_maps.map; tile = s.tile }
  | None -> Error (s.map ^ ": no Safari Zone map")

let rec steps_of w ~facing acc = function
  | [] -> Ok (List.rev acc)
  | (leg : _ Grid_planning.Leg.t) :: rest ->
      Result.bind (step_of w ~facing leg) (fun s ->
          steps_of w ~facing:(Some leg.facing_after) (s :: acc) rest)

let ( let* ) = Result.bind

let leg_steps w (from : spot) (goal : spot) =
  let* place = place_of w from in
  let target : Pokemon_engine.Pose.grid =
    { map = goal.map; tiles = [ goal.tile ]; facing = goal.facing }
  in
  let* legs =
    Frlg_overworld.Route_target.plan w ~from:place ~facing:from.facing target
  in
  steps_of w ~facing:from.facing [] legs

let plan w (area : Route.area) =
  let to_grass from = leg_steps w from (grass area) in
  let* walk =
    match area with
    | Center | East -> to_grass arrival
    | North | West ->
        let* shore = leg_steps w arrival pond_shore in
        let* on = to_grass surf_water in
        Ok (shore @ surf @ on)
  in
  Ok { area; walk }

let maps_dir = "third_party/PokemonSimulation/data/games/frlg/maps"

let map_names =
  [
    "FuchsiaCity_SafariZone_Entrance";
    center_map;
    "SafariZone_East";
    "SafariZone_North";
    "SafariZone_West";
  ]

let load_world () =
  let* dir = Repo_io.Repo_files.require maps_dir in
  let rec all acc = function
    | [] -> Ok (world (List.rev acc))
    | name :: rest ->
        let* m = Map_file.load_runtime ~maps_dir:dir name in
        all (m :: acc) rest
  in
  all [] map_names

let loaded = lazy (load_world ())
let load area = Result.bind (Lazy.force loaded) (fun w -> plan w area)
let sum steps = List.fold_left (fun ms s -> ms + s.ms) 0 steps
let walk_ms t = sum t.walk
let duration_ms t = Route.entrance_ms + walk_ms t
let presses t = List.concat_map (fun s -> s.commands) (entrance @ t.walk)
