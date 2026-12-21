(* The way to a checkpoint's start from wherever the save stands: walk when a
   walk reaches it, else out of the building, Fly within the region, and the
   Seagallop across Kanto and the Sevii Islands. Walks are faked: a walk
   reaches a pose on the same map, or between a town and its harbor. A fake
   player makes each move, so a case reads as the whole connection. *)

open Frlg_actions
module C = Start_connection
module Pose = Pokemon_engine.Pose

let table = Result.get_ok (Fly_towns.load ())

let town_of map =
  match String.index_opt map '_' with
  | Some i -> String.sub map 0 i
  | None -> map

let walks (from : Pose.observed) (goal : Pose.grid) =
  town_of from.at_map = town_of goal.map

let indoors map = String.contains map '_'
let tile x y : Grid_geometry.Tile_pos.t = { x; y }

let at map x y : Pose.observed =
  { at_map = map; at_tile = tile x y; faces = None }

let start map x y : Pose.grid = { map; tiles = [ tile x y ]; facing = None }

let outside map =
  match
    List.find_opt (fun (t : Fly_towns.town) -> t.name = town_of map) table.towns
  with
  | Some t -> t.landing
  | None -> at (town_of map) 0 0

let arrive (g : Pose.grid) =
  match g.tiles with
  | t :: _ -> { Pose.at_map = g.map; at_tile = t; faces = g.facing }
  | [] -> at g.map 0 0

let sail_to dest =
  if dest = "VermilionCity" then at dest 23 32 else at (dest ^ "_Harbor") 8 5

let after here = function
  | C.Walk_to g -> arrive g
  | Walk_outdoors -> outside here.Pose.at_map
  | Fly town -> town.landing
  | Sail dest -> sail_to dest

let text = function
  | C.Walk_to g -> "walk " ^ g.map
  | Walk_outdoors -> "out"
  | Fly t -> "fly " ^ t.name
  | Sail d -> "sail " ^ d

let rec connect_from ~walks here target made acc =
  if made > C.max_moves then String.concat ", " (List.rev ("too many" :: acc))
  else
    let where : C.where = { at = here; outdoors = not (indoors here.at_map) } in
    match C.next_move table ~walks where target with
    | Error e -> String.concat ", " (List.rev (e :: acc))
    | Ok (Walk_to g as m) when g = target ->
        String.concat ", " (List.rev (text m :: acc))
    | Ok m ->
        connect_from ~walks (after here m) target (made + 1) (text m :: acc)

let connect_with ~walks here target = connect_from ~walks here target 0 []
let route here target = connect_with ~walks here target
let region map = Option.value ~default:"none" (C.region_of table map)
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "start_connection"
    [
      case "a walk that reaches the start is all"
        (fun () ->
          route
            (at "CeladonCity_PokemonCenter_1F" 7 4)
            (start "CeladonCity" 48 12))
        "walk CeladonCity";
      case "indoors in another town: out, Fly, walk"
        (fun () ->
          route
            (at "CinnabarIsland_PokemonLab_Lounge" 3 3)
            (start "CeladonCity" 26 24))
        "out, fly CeladonCity, walk CeladonCity";
      case "Kanto to Four Island: Vermilion's pier, the Seagallop, walk"
        (fun () -> route (at "CeladonCity" 26 24) (start "FourIsland" 10 10))
        "fly VermilionCity, walk VermilionCity, sail FourIsland, walk \
         FourIsland";
      case "Six Island to Kanto: its harbor, the Seagallop, Fly"
        (fun () ->
          route (at "SixIsland_PokemonCenter_1F" 7 4) (start "FuchsiaCity" 11 2))
        "walk SixIsland_Harbor, sail VermilionCity, fly FuchsiaCity, walk \
         FuchsiaCity";
      case
        "Seven Island to Five Island: Six Island's harbor sails to Four \
         Island's"
        (fun () -> route (at "SevenIsland" 5 5) (start "FiveIsland" 18 7))
        "fly SixIsland, walk SixIsland_Harbor, sail FourIsland, out, fly \
         FiveIsland, walk FiveIsland";
      case "a Celadon save to a Five Island start: the Seagallop, then Fly"
        (fun () -> route (at "CeladonCity" 39 21) (start "FiveIsland" 8 10))
        "fly VermilionCity, walk VermilionCity, sail FourIsland, out, fly \
         FiveIsland, walk FiveIsland";
      case "a walk grid joining Celadon to Vermilion still Flies between towns"
        (fun () ->
          connect_with
            ~walks:(fun _ _ -> true)
            (at "CeladonCity" 39 21) (start "FiveIsland" 8 10))
        "fly VermilionCity, walk VermilionCity, sail FourIsland, out, fly \
         FiveIsland, walk FiveIsland";
      case "a save on Navel Rock is not connected"
        (fun () ->
          route (at "NavelRock_Harbor" 8 5) (start "CeladonCity" 48 12))
        "NavelRock_Harbor is in no region a connection reaches";
      case "regions: an island's maps, Mt. Ember, Kanto"
        (fun () ->
          String.concat " "
            (List.map region
               [
                 "FourIsland_IcefallCave_Entrance";
                 "MtEmber_Summit";
                 "Route12";
                 "BirthIsland_Exterior";
               ]))
        "sevii_45 sevii_123 kanto none";
    ]
