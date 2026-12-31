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

let town_of center =
  match String.index_opt center '_' with
  | Some i -> String.sub center 0 i
  | None -> center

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

let warp warp_pos enter destination : Map_features.warp =
  { warp_pos; enter; destination = Some destination; one_way = false }

let stairs : Tile_pos.t = { x = 1; y = 6 }

(* The stairs are pret's warp after the mat's, in every Center. *)
let stairs_point center =
  Printf.sprintf "warp_%d" (List.length (mat_order center))

let mat_warp outside x : Map_features.warp =
  let enter : Map_features.warp_entry =
    if x = mat.x then Walk South else Walk_into
  in
  warp { mat with x } enter outside

let upstairs center = town_of center ^ "_PokemonCenter_2F"

let object_of_person (p : Center_people.person) : Map_features.map_object =
  let facing, wander =
    match p.motion with
    | Faces d -> (Some d, None)
    | Turns -> (None, None)
    | Wanders { min; max } ->
        (None, Some Map_features.{ top_left = min; bottom_right = max })
  in
  {
    object_name = p.name;
    kind = Npc;
    object_pos = p.at;
    facing;
    wander;
    wander_loop = false;
    trainer = None;
    hide_flag = p.hide_flag;
    script = p.script;
  }

(* The template's nurse, whose script is named for her Center. *)
let nurse_of center (o : Map_features.map_object) =
  { o with script = Option.map (fun s -> center ^ "_" ^ s) o.script }

(* The template's points and a "warp_<n>" for each warp. *)
let warp_points (template : Map_data.t) (warps : Map_features.warp list) =
  List.fold_left
    (fun (n, points) (w : Map_features.warp) ->
      ( n + 1,
        Map_data.String_map.add (Printf.sprintf "warp_%d" n) w.warp_pos points
      ))
    (0, template.points) warps
  |> snd

let not_standard center =
  Error (center ^ " does not use LAYOUT_POKEMON_CENTER_1F")

let fill (template : Map_data.t) ~name ~warps ~objects : Map_data.t =
  {
    template with
    name;
    warps;
    points = warp_points template warps;
    objects = objects template.objects;
  }

let first_floor_template =
  lazy
    (Map_file.of_string ~source_name:"coded pokemon_center_1f"
       Center_templates.first_floor)

let second_floor_template =
  lazy
    (Map_file.of_string ~source_name:"coded pokemon_center_2f"
       Center_templates.second_floor)

let floor_of_template ~center ~name ~template ~warps ~objects =
  if is_standard center then
    Lazy.force template |> Result.map (fill ~name ~warps ~objects)
  else not_standard center

let room ~center ~outside =
  let up : Map_features.warp_destination =
    { to_map = upstairs center; to_point = "warp_0" }
  in
  floor_of_template ~center ~name:center ~template:first_floor_template
    ~warps:
      (List.map (mat_warp outside) (mat_order center)
      @ [ warp stairs Step_on up ])
    ~objects:(fun nurse ->
      List.map (nurse_of center) nurse
      @ List.map object_of_person (Center_people.of_town (town_of center)))

let direct_corner_front : Tile_pos.t = { x = 10; y = 4 }

let upstairs_room ~center =
  floor_of_template ~center ~name:(upstairs center)
    ~template:second_floor_template
    ~warps:
      [
        warp stairs Step_on { to_map = center; to_point = stairs_point center };
      ]
    ~objects:Fun.id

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
