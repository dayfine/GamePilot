(* Repel step-budget simulation for FireRed plans (walk_plans): tracks active
   Repel steps (100 / 200 / 250) across a plan's events and flags routes that
   walk onto wild-encounter tiles after Repel expires while fight_wild is
   false. *)

open Grid_maps
open Frlg_overworld
module Frlg_world = Frlg_overworld_fixtures.Frlg_world

let class_name = "repel budget"

let steps_of_item = function
  | "repel" -> Some 100
  | "super-repel" -> Some 200
  | "max-repel" -> Some 250
  | _ -> None

type state = Inactive | Active of int
type report = { state : state; unrepelled : int; first_tile : string option }

(* FRLG cave/dungeon maps where plain floor tiles roll wild encounters.
   PokemonTower_1F and 2F have no wild encounters, so only 3F..7F are listed. *)
let cave_encounter_prefixes =
  [
    "MtMoon_";
    "DiglettsCave_";
    "RockTunnel_";
    "PokemonTower_3F";
    "PokemonTower_4F";
    "PokemonTower_5F";
    "PokemonTower_6F";
    "PokemonTower_7F";
    "SeafoamIslands_";
    "PokemonMansion_";
    "VictoryRoad_";
    "CeruleanCave_";
    "PowerPlant";
    "MtEmber_RubyPath_";
    "FourIsland_IcefallCave_";
    "FiveIsland_LostCave";
    "SixIsland_AlteringCave";
    "SixIsland_DottedHole";
  ]

let is_cave_encounter_map name =
  List.exists
    (fun prefix -> String.starts_with ~prefix name)
    cave_encounter_prefixes

let is_wild_tile (world : Frlg_steps.world) (place : Connected_maps.place) =
  if Frlg_steps.on_wild world place then true
  else
    let map = Connected_maps.map world.maps place.map in
    if not (is_cave_encounter_map map.name) then false
    else
      match Grid.find map.tiles place.tile with
      | Some (Open | Ice | Thin_ice | Stop_spin | Strength_button) -> true
      | _ -> false

let advance state ~world ~fight_wild
    (steps : Connected_maps.place Grid_planning.Leg.step list) =
  let step_one acc (s : Connected_maps.place Grid_planning.Leg.step) =
    if s.warped then acc
    else
      match acc.state with
      | Inactive -> acc
      | Active n when n > 0 -> { acc with state = Active (n - 1) }
      | Active _ ->
          if (not fight_wild) && is_wild_tile world s.next then
            let first_tile =
              match acc.first_tile with
              | Some _ -> acc.first_tile
              | None -> Some (Frlg_world.place_text world s.next)
            in
            { acc with unrepelled = acc.unrepelled + 1; first_tile }
          else acc
  in
  List.fold_left step_one { state; unrepelled = 0; first_tile = None } steps

let decrement state n =
  match state with
  | Inactive -> Inactive
  | Active rem -> Active (max 0 (rem - n))

let merge a b =
  match (a, b) with
  | Active x, Active y -> Active (min x y)
  | Active x, Inactive | Inactive, Active x -> Active x
  | Inactive, Inactive -> Inactive

let format_line report =
  match (report.unrepelled, report.first_tile) with
  | n, Some tile when n > 0 ->
      Some
        (Printf.sprintf "%s: %d unrepelled wild steps (first: %s)" class_name n
           tile)
  | _ -> None

let tally ~was_active report =
  if not was_active then []
  else [ (class_name, 1, if report.unrepelled > 0 then 1 else 0) ]
