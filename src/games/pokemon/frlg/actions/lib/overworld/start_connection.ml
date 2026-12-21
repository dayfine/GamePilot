module Pose = Pokemon_engine.Pose

type move =
  | Walk_to of Pose.grid
  | Walk_outdoors
  | Fly of Fly_towns.town
  | Sail of string

type where = { at : Pose.observed; outdoors : bool }

let max_moves = 8
let kanto = "kanto"
let vermilion = "VermilionCity"

(* Mt. Ember is One Island's (pokefirered region_map_layout_sevii_123.h). *)
let mt_ember = ("MtEmber", "sevii_123")
let unreached = [ "NavelRock"; "BirthIsland" ]

(* The island each Sevii region sails from and to: its first town with a
   harbor, as 00-sail-home-from-sevii uses Six Island's. *)
let harbor_towns =
  [
    ("sevii_123", "OneIsland");
    ("sevii_45", "FourIsland");
    ("sevii_67", "SixIsland");
  ]

let starts_with ~prefix s = String.starts_with ~prefix s

let region_of (towns : Fly_towns.t) map =
  let sevii (t : Fly_towns.town) =
    t.region <> kanto && starts_with ~prefix:t.name map
  in
  if List.exists (fun prefix -> starts_with ~prefix map) unreached then None
  else if starts_with ~prefix:(fst mt_ember) map then Some (snd mt_ember)
  else
    match List.find_opt sevii towns.towns with
    | Some t -> Some t.region
    | None -> Some kanto

(* Vermilion's Seagallop sailor (places.json vermilion_harbor_sailor); a Sevii
   harbor's, above whom the crossing lands (Seagallop.arrival). *)
let vermilion_pier : Pose.grid =
  { map = vermilion; tiles = [ { x = 24; y = 32 } ]; facing = Some South }

let harbor_pier town : Pose.grid =
  { map = town ^ "_Harbor"; tiles = [ { x = 8; y = 5 } ]; facing = Some South }

let harbor_town region =
  match List.assoc_opt region harbor_towns with
  | Some town -> Ok town
  | None -> Error (Printf.sprintf "no Seagallop harbor in region %s" region)

let ( let* ) = Result.bind

let preferred (goal : Pose.grid) candidates =
  match
    List.find_opt (fun (t : Fly_towns.town) -> t.name = goal.map) candidates
  with
  | Some t -> Some t
  | None -> List.nth_opt candidates 0

let fly_toward (towns : Fly_towns.t) ~walks ~region (goal : Pose.grid) =
  let reaches (t : Fly_towns.town) =
    t.region = region && walks t.landing goal
  in
  match preferred goal (List.filter reaches towns.towns) with
  | Some t -> Ok (Fly t)
  | None ->
      Error
        (Printf.sprintf "no Fly town of %s walks to %s" region
           (Pose.grid_to_string goal))

(* A map's town: its name before the first '_' (CeladonCity_GameCorner,
   SixIsland_Harbor). *)
let town_of map =
  match String.index_opt map '_' with
  | Some i -> String.sub map 0 i
  | None -> map

let local (at : Pose.observed) (goal : Pose.grid) =
  town_of at.at_map = town_of goal.map

(* The Fly town the goal stands in, when the player is not there yet. *)
let goal_town (towns : Fly_towns.t) ~region (goal : Pose.grid) =
  List.find_opt
    (fun (t : Fly_towns.town) -> t.region = region && t.name = town_of goal.map)
    towns.towns

(* Walks stay within a town; between towns the walk grid may connect
   (Celadon to Vermilion by Routes 7 and 6), but Fly is the sure way. A goal
   off any Fly town (a route) is walked to when a walk reaches it. *)
let toward towns ~walks where ~region goal =
  let fly t = if where.outdoors then Ok (Fly t) else Ok Walk_outdoors in
  if local where.at goal && walks where.at goal then Ok (Walk_to goal)
  else
    match goal_town towns ~region goal with
    | Some t when not (local where.at goal) -> fly t
    | _ when walks where.at goal -> Ok (Walk_to goal)
    | _ when not where.outdoors -> Ok Walk_outdoors
    | _ -> fly_toward towns ~walks ~region goal

(* With the Rainbow Pass every harbor sails to every other (Seagallop). *)
let cross towns ~walks where ~here ~there =
  let* pier =
    if here = kanto then Ok vermilion_pier
    else Result.map harbor_pier (harbor_town here)
  in
  let* dest = if there = kanto then Ok vermilion else harbor_town there in
  if Pose.grid_matches pier where.at then Ok (Sail dest)
  else toward towns ~walks where ~region:here pier

let region_or_error towns map =
  match region_of towns map with
  | Some r -> Ok r
  | None -> Error (Printf.sprintf "%s is in no region a connection reaches" map)

let next_move towns ~walks where (target : Pose.grid) =
  if local where.at target && walks where.at target then Ok (Walk_to target)
  else
    let* here = region_or_error towns where.at.at_map in
    let* there = region_or_error towns target.map in
    if here = there then toward towns ~walks where ~region:here target
    else cross towns ~walks where ~here ~there
