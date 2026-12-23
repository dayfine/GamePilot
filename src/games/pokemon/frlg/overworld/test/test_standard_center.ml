(* The coded floors of a Center in the shared layout: the ground floor's warps in
   pret's order, its people, the town's door joined to it, the second floor, and sb-01's walk
   from Cinnabar's Fly landing to Bill. *)

open Grid_maps
open Grid_geometry
open Frlg_overworld_fixtures
open Frlg_world
module Center = Frlg_overworld.Standard_center
module Route_target = Frlg_overworld.Route_target

let outside : Map_features.warp_destination =
  { to_map = "CinnabarIsland"; to_point = "warp_3" }

let room center =
  match Center.room ~center ~outside with
  | Ok room -> room
  | Error e -> failwith e

let warps center () =
  (room center).warps
  |> List.map (fun (w : Map_features.warp) -> Tile_pos.to_string w.warp_pos)
  |> String.concat " "

let people center () =
  (room center).objects
  |> List.map (fun (o : Map_features.map_object) ->
         o.object_name ^ " " ^ Tile_pos.to_string o.object_pos)
  |> String.concat ", "

let not_standard () =
  match Center.room ~center:"OneIsland_PokemonCenter_1F" ~outside with
  | Ok _ -> "a room"
  | Error e -> e

let upstairs_warps () =
  match Center.upstairs_room ~center:"ViridianCity_PokemonCenter_1F" with
  | Error e -> e
  | Ok up ->
      up.warps
      |> List.map (fun (w : Map_features.warp) ->
             let into (d : Map_features.warp_destination) =
               d.to_map ^ " " ^ d.to_point
             in
             Printf.sprintf "%s %s -> %s" up.name
               (Tile_pos.to_string w.warp_pos)
               (Option.fold ~none:"nowhere" ~some:into w.destination))
      |> String.concat " "

let cinnabar_names = [ "CinnabarIsland"; "CinnabarIsland_Gym" ]

let world_with_rooms () =
  Frlg_overworld.Frlg_steps.world ~edge_stalls:false ~rock_stairs
    (Connected_maps.create (Center.with_rooms (List.map load cinnabar_names)))

let added () =
  let w = world_with_rooms () in
  string_of_bool
    (Option.is_some
       (Connected_maps.find w.maps "CinnabarIsland_PokemonCenter_1F"))

let walk_to ~from:(map, x, y, facing) (goal_map, tx, ty, goal_facing) () =
  let w = world_with_rooms () in
  let goal : Pokemon_engine.Pose.grid =
    {
      map = goal_map;
      tiles = [ { x = tx; y = ty } ];
      facing = Some goal_facing;
    }
  in
  legs_text w
    (Route_target.plan w ~from:(place w map x y) ~facing:(Some facing) goal)

let walk ~from (tx, ty, goal_facing) =
  walk_to ~from ("CinnabarIsland_PokemonCenter_1F", tx, ty, goal_facing)

let first_floor = "CinnabarIsland_PokemonCenter_1F"
let second_floor = "CinnabarIsland_PokemonCenter_2F"
let case name input expectation = { Table_test.name; input; expectation }

let () =
  Table_test.run "standard_center"
    [
      case "Cinnabar's warps: the mat's middle first, then the stairs"
        (warps "CinnabarIsland_PokemonCenter_1F")
        "(7, 8) (6, 8) (8, 8) (1, 6)";
      case "the mainland's: the mat west to east"
        (warps "ViridianCity_PokemonCenter_1F")
        "(6, 8) (7, 8) (8, 8) (1, 6)";
      case "the Sevii Islands': the mat's middle alone"
        (warps "TwoIsland_PokemonCenter_1F")
        "(7, 8) (1, 6)";
      case "Cinnabar's people, Bill among them"
        (people "CinnabarIsland_PokemonCenter_1F")
        "nurse (7, 2), cooltrainer_f (2, 4), gentleman (9, 7), youngster (14, \
         6), bill (11, 5)";
      case "Pewter's people, as pret lists them"
        (people "PewterCity_PokemonCenter_1F")
        "nurse (7, 2), jigglypuff (2, 2), gentleman (4, 8), youngster (1, 2), \
         woman_1 (13, 2), gba_kid (10, 7), gba_kid (14, 6)";
      case "One Island's Center has its own layout" not_standard
        "OneIsland_PokemonCenter_1F does not use LAYOUT_POKEMON_CENTER_1F";
      case "Cinnabar's door brings its Center's room in" added "true";
      case "from the Fly landing up to the counter, held to it"
        (walk ~from:("CinnabarIsland", 14, 12, South) (7, 4, North))
        "north 1 (warp) -> CinnabarIsland_PokemonCenter_1F (7, 8) north; north \
         4 (to wall) -> CinnabarIsland_PokemonCenter_1F (7, 4) north";
      case "from the counter to west of Bill, round the table"
        (walk
           ~from:("CinnabarIsland_PokemonCenter_1F", 7, 4, North)
           (10, 5, East))
        "south 1 -> CinnabarIsland_PokemonCenter_1F (7, 5) south; east 3 (to \
         wall) -> CinnabarIsland_PokemonCenter_1F (10, 5) east";
      case "out of the Center onto the town's door point"
        (walk_to
           ~from:("CinnabarIsland_PokemonCenter_1F", 7, 8, South)
           ("CinnabarIsland", 14, 12, South))
        "south 1 (warp) -> CinnabarIsland (14, 12) south";
      case "the second floor's stairs lead to the first's" upstairs_warps
        "ViridianCity_PokemonCenter_2F (1, 6) -> ViridianCity_PokemonCenter_1F \
         warp_3";
      case "from the counter up to the Direct Corner attendant"
        (walk_to ~from:(first_floor, 7, 4, North) (second_floor, 10, 4, North))
        "south 2 -> CinnabarIsland_PokemonCenter_1F (7, 6) south; west 6 \
         (warp) -> CinnabarIsland_PokemonCenter_2F (1, 6) west; east 9 -> \
         CinnabarIsland_PokemonCenter_2F (10, 6) east; north 2 (to wall) -> \
         CinnabarIsland_PokemonCenter_2F (10, 4) north";
      case "and back down to the PC"
        (walk_to ~from:(second_floor, 10, 4, North) (first_floor, 11, 2, North))
        "south 2 -> CinnabarIsland_PokemonCenter_2F (10, 6) south; west 9 \
         (warp) -> CinnabarIsland_PokemonCenter_1F (1, 6) west; east 6 -> \
         CinnabarIsland_PokemonCenter_1F (7, 6) east; north 2 (to wall) -> \
         CinnabarIsland_PokemonCenter_1F (7, 4) north; east 4 -> \
         CinnabarIsland_PokemonCenter_1F (11, 4) east; north 2 (to wall) -> \
         CinnabarIsland_PokemonCenter_1F (11, 2) north";
    ]
