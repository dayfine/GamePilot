open Grid_maps
open Grid_geometry

let mat : Tile_pos.t = { x = 7; y = 8 }
let nurse_front : Tile_pos.t = { x = 7; y = 4 }
let pc_front : Tile_pos.t = { x = 11; y = 2 }

(* The fork adds the room for any map named _PokemonCenter_1F with no map;
   here only these, and it replaces PokemonSimulation's map of them. *)
let centers =
  [
    "CeladonCity_PokemonCenter_1F";
    "CeruleanCity_PokemonCenter_1F";
    "CinnabarIsland_PokemonCenter_1F";
    "FiveIsland_PokemonCenter_1F";
    "FourIsland_PokemonCenter_1F";
    "FuchsiaCity_PokemonCenter_1F";
    "LavenderTown_PokemonCenter_1F";
    "PewterCity_PokemonCenter_1F";
    "Route10_PokemonCenter_1F";
    "Route4_PokemonCenter_1F";
    "SaffronCity_PokemonCenter_1F";
    "SevenIsland_PokemonCenter_1F";
    "SixIsland_PokemonCenter_1F";
    "ThreeIsland_PokemonCenter_1F";
    "TwoIsland_PokemonCenter_1F";
    "VermilionCity_PokemonCenter_1F";
    "ViridianCity_PokemonCenter_1F";
  ]

let is_standard name = List.mem name centers

(* The fork's Center room (Overworld/PokemonFRLG_CodedRooms.cpp) in the
   runtime map format: LAYOUT_POKEMON_CENTER_1F's collision and elevation from
   pokefirered data/layouts/PokemonCenter_1F/map.bin at ce6406d8, the nurse
   and the PC's stand; %s are the name, the points, the warps and the other
   people (Center_people). *)
let room_text : (_, unit, string) format =
  {|{
  "format": "pokesim-runtime-map/2",
  "name": "%s",
  "source": {
    "decomp_file": "data/layouts/PokemonCenter_1F/map.bin",
    "revision": "ce6406d8c2eaf46d543c8a2606de0c3cb1951982",
    "date": "2026-11-09"
  },
  "allow_running": false,
  "tiles": ["#.#############", "###############", "....###..##....",
            "....#######....", "...............", "...............",
            "#..........##..", "...........##..", "...............",
            "###############"],
  "elevation": ["030000000000000", "000000000000000", "333300033003333",
                "333300000003333", "333333333333333", "330333333333333",
                "044033333330033", "330333333330033", "333333333333333",
                "000000000000000"],
  "points": {%s"mat": [7, 8], "nurse_front": [7, 4], "pc_front": [11, 2]},
  "warps": [%s
    {"coord": [1, 6], "enter": "step_on", "to_map": "%s_PokemonCenter_2F",
     "to_point": "warp_0"}],
  "npcs": [
    {"name": "nurse", "coord": [7, 2], "facing": "south",
     "source_script": "%s_EventScript_Nurse"}%s]
}|}

let town_of center =
  match String.index_opt center '_' with
  | Some i -> String.sub center 0 i
  | None -> center

let tile (t : Tile_pos.t) = Printf.sprintf "[%d, %d]" t.x t.y
let field key = Option.fold ~none:"" ~some:(Printf.sprintf {|, "%s": "%s"|} key)

let motion_json : Center_people.motion -> string = function
  | Faces d -> Printf.sprintf {|, "facing": "%s"|} (Direction.name d)
  | Turns -> ""
  | Wanders { min; max } ->
      Printf.sprintf {|, "wander": {"min": %s, "max": %s}|} (tile min)
        (tile max)

(* A person of Center_people in the runtime map format. *)
let person_json (p : Center_people.person) =
  Printf.sprintf
    {|,
    {"name": "%s", "coord": %s%s%s%s}|}
    p.name (tile p.at) (motion_json p.motion)
    (field "hide_flag" p.hide_flag)
    (field "source_script" p.script)

let people center =
  String.concat ""
    (List.map person_json (Center_people.of_town (town_of center)))

let sevii =
  [
    "TwoIsland";
    "ThreeIsland";
    "FourIsland";
    "FiveIsland";
    "SixIsland";
    "SevenIsland";
  ]

(* The mat's warps in each Center's map.json order, so "warp_<n>" is pret's:
   the mainland's list the mat west to east, Cinnabar's starts in the middle,
   and the Sevii Islands' (Two to Seven) have the middle tile alone. The fork
   uses the mainland's order for all. *)
let mat_order center =
  if town_of center = "CinnabarIsland" then [ 7; 6; 8 ]
  else if List.mem (town_of center) sevii then [ 7 ]
  else [ 6; 7; 8 ]

let mat_points center =
  List.mapi (Printf.sprintf "\"warp_%d\": [%d, 8], ") (mat_order center)
  |> String.concat ""

let mat_warp (outside : Map_features.warp_destination) x =
  Printf.sprintf
    {|
    {"coord": [%d, 8], "enter": "%s", "to_map": "%s", "to_point": "%s"},|}
    x
    (if x = mat.x then "walk_south" else "walk_into")
    outside.to_map outside.to_point

(* The stairs (1, 6) are pret's warp after the mat's, in every Center. *)
let stairs_point center =
  Printf.sprintf "\"warp_%d\": [1, 6], " (List.length (mat_order center))

let room ~center ~outside =
  if not (is_standard center) then
    Error (center ^ " does not use LAYOUT_POKEMON_CENTER_1F")
  else
    Map_file.of_string ~source_name:("coded " ^ center)
      (Printf.sprintf room_text center
         (mat_points center ^ stairs_point center)
         (String.concat "" (List.map (mat_warp outside) (mat_order center)))
         (town_of center) center (people center))

let upstairs center = town_of center ^ "_PokemonCenter_2F"
let direct_corner_front : Tile_pos.t = { x = 10; y = 4 }

(* LAYOUT_POKEMON_CENTER_2F from pokefirered map.bin at ce6406d8, people from
   each <Center>_2F/map.json (the same in all): three attendants behind the
   counter and the hidden Mystery Gift man. %s: the name, the 1F, its stairs'
   warp. The doors behind the counter are left out (the attendants lead the
   player through). Column x = 14 of rows 4 to 8 is blocked, unlike map.bin:
   on the consoles east taps along rows 4 and 6 stop at x = 13. *)
let upstairs_text : (_, unit, string) format =
  {|{
  "format": "pokesim-runtime-map/2",
  "name": "%s",
  "source": {
    "decomp_file": "data/layouts/PokemonCenter_2F/map.bin",
    "revision": "ce6406d8c2eaf46d543c8a2606de0c3cb1951982",
    "date": "2026-12-20"
  },
  "allow_running": false,
  "tiles": ["###############", "###############", "...#....#...##.",
            "##############.", "..............#", "..............#",
            "#.............#", "..............#", "...#.........##",
            "###############"],
  "elevation": ["000000000000000", "000000000000000", "333033330333003",
                "000000000000003", "333333333333333", "330333333333333",
                "044033333333333", "330333333333333", "333033333333303",
                "000000000000000"],
  "points": {"warp_0": [1, 6], "direct_corner_front": [10, 4]},
  "warps": [
    {"coord": [1, 6], "enter": "step_on", "to_map": "%s",
     "to_point": "warp_%d"}],
  "npcs": [
    {"name": "wireless_club_attendant", "coord": [2, 2], "facing": "south",
     "source_script": "CableClub_EventScript_WirelessClubAttendant"},
    {"name": "union_room_attendant", "coord": [6, 2], "facing": "south",
     "source_script": "CableClub_EventScript_UnionRoomAttendant"},
    {"name": "direct_corner_attendant", "coord": [10, 2], "facing": "south",
     "source_script": "CableClub_EventScript_DirectCornerAttendant"},
    {"name": "mystery_gift_man", "coord": [1, 2], "facing": "south",
     "hide_flag": "FLAG_HIDE_MG_DELIVERYMEN",
     "source_script": "CableClub_EventScript_MysteryGiftMan"}]
}|}

let upstairs_room ~center =
  if not (is_standard center) then
    Error (center ^ " does not use LAYOUT_POKEMON_CENTER_1F")
  else
    Map_file.of_string
      ~source_name:("coded " ^ upstairs center)
      (Printf.sprintf upstairs_text (upstairs center) center
         (List.length (mat_order center)))

type door_point = Standard_center_door

let door_point_name Standard_center_door = "standard_center_door"

(* As the fork adds the room (Overworld/PokemonFRLG_CodedRooms.cpp): the town
   gets a point on its door, for the mat's warps to land on. *)
let with_door_point (town : Map_data.t) (door : Tile_pos.t) =
  let name = door_point_name Standard_center_door in
  ({ town with points = Map_data.String_map.add name door town.points }, name)

let loaded maps name = List.exists (fun (m : Map_data.t) -> m.name = name) maps

(* The first unmapped standard Center whose door is on [town]. *)
let unmapped_door maps (town : Map_data.t) =
  List.find_map
    (fun (w : Map_features.warp) ->
      match w.destination with
      | Some d when is_standard d.to_map && not (loaded maps d.to_map) ->
          Some (w.warp_pos, d.to_map)
      | _ -> None)
    town.warps

let add_room maps (towns, rooms) (town : Map_data.t) =
  match unmapped_door (maps @ rooms) town with
  | None -> (town :: towns, rooms)
  | Some (door, center) -> (
      let town, point = with_door_point town door in
      match
        ( room ~center ~outside:{ to_map = town.name; to_point = point },
          upstairs_room ~center )
      with
      | Ok r, Ok up -> (town :: towns, up :: r :: rooms)
      | Ok r, Error _ -> (town :: towns, r :: rooms)
      | Error _, _ -> (town :: towns, rooms))

let with_rooms maps =
  let towns, rooms = List.fold_left (add_room maps) ([], []) maps in
  List.rev towns @ List.rev rooms
