open Grid_geometry

type map_object =
  | Npc of string
  | Item of string
  | Hidden_item of string
  | Warp of { warp : string; to_map : string }
  | Not_in_maps of { what : string; tile : Tile_pos.t option }

type place = {
  name : string;
  map : string;
  stand : Tile_pos.t;
  facing : Direction.t;
  map_object : map_object;
}

type t = { places : place list; towns : Towns.t }

let format = "gamepilot-places/1"
let asset = "src/games/pokemon/frlg/places/places.json"
let ( let* ) = Result.bind

module D = Engine_expand.Table_decode

let error = D.error
let field = D.field
let string = D.string
let fields = D.as_object

let tile where key = function
  | `List [ `Int x; `Int y ] -> Ok { Tile_pos.x; y }
  | _ -> error where "%s is not [x, y]." key

let known_fields_only = D.known_fields_only
let object_kinds = [ "npc"; "item"; "hidden_item"; "warp"; "not_in_maps" ]

let not_in_maps where obj =
  let* () = known_fields_only where [ "not_in_maps"; "tile" ] obj in
  let* what = string where "not_in_maps" obj in
  let* tile =
    match List.assoc_opt "tile" obj with
    | None -> Ok None
    | Some v -> Result.map Option.some (tile where "tile" v)
  in
  Ok (Not_in_maps { what; tile })

let warp where obj =
  let* () = known_fields_only where [ "warp"; "to_map" ] obj in
  let* warp = string where "warp" obj in
  let* to_map = string where "to_map" obj in
  Ok (Warp { warp; to_map })

let one_key where key obj make =
  let* () = known_fields_only where [ key ] obj in
  Result.map make (string where key obj)

let map_object where obj =
  let where = where ^ "object." in
  match List.filter (fun k -> List.mem_assoc k obj) object_kinds with
  | [ "npc" ] -> one_key where "npc" obj (fun s -> Npc s)
  | [ "item" ] -> one_key where "item" obj (fun s -> Item s)
  | [ "hidden_item" ] ->
      one_key where "hidden_item" obj (fun s -> Hidden_item s)
  | [ "warp" ] -> warp where obj
  | [ "not_in_maps" ] -> not_in_maps where obj
  | [] -> error where "names none of npc, item, hidden_item, warp, not_in_maps."
  | kinds ->
      error where "names more than one kind (%s)." (String.concat ", " kinds)

let facing where obj =
  let* name = string where "facing" obj in
  match Direction.of_name name with
  | Some d -> Ok d
  | None -> error where "facing \"%s\" is not a direction." name

let place where (name, value) =
  let* obj = fields (where ^ "places.") name value in
  let where = Printf.sprintf "%splaces.%s." where name in
  let* () =
    known_fields_only where [ "map"; "object"; "stand"; "facing" ] obj
  in
  let* map = string where "map" obj in
  let* stand = Result.bind (field where "stand" obj) (tile where "stand") in
  let* facing = facing where obj in
  let* o = Result.bind (field where "object" obj) (fields where "object") in
  let* map_object = map_object where o in
  Ok { name; map; stand; facing; map_object }

let parse ~source json =
  let where = source ^ ": " in
  let* top = fields where "the table" json in
  let* () =
    known_fields_only where [ "format"; "game"; "places"; "towns" ] top
  in
  let* named = string where "format" top in
  let* () =
    if named = format then Ok ()
    else error where "format is \"%s\", not %s." named format
  in
  let* places =
    Result.bind (field where "places" top) (fields where "places")
  in
  let* places = D.all_ok (List.map (place where) places) in
  let names = List.map (fun p -> p.name) places in
  let* towns =
    match List.assoc_opt "towns" top with
    | None -> Ok Towns.empty
    | Some towns -> Towns.parse ~where ~places:names towns
  in
  Ok { places; towns }

let read () =
  Result.bind (Repo_io.Repo_files.read_json asset) (parse ~source:"places.json")

let loaded = lazy (read ())
let load () = Lazy.force loaded
let places t = t.places
let towns t = t.towns

let find t name =
  match List.find_opt (fun p -> p.name = name) t.places with
  | Some p -> Ok p
  | None ->
      Error
        (Name_suggestion.unknown ~what:"place" name
           (List.map (fun p -> p.name) t.places))

let pose_of_place p : Pokemon_engine.Pose.grid =
  { map = p.map; tiles = [ p.stand ]; facing = Some p.facing }

let center_map_of_fly t fly =
  match Towns.find_by_fly t.towns fly with
  | None -> None
  | Some town ->
      Result.to_option (Result.map (fun p -> p.map) (find t town.nurse))

let center_nurse t name =
  let town =
    match Towns.find_by_fly t.towns name with
    | Some town -> Ok town
    | None -> Towns.find t.towns name
  in
  let* town = town in
  Result.map pose_of_place (find t town.nurse)

let spot p : Checkpoints_expand.Place_routes.spot =
  { map = p.map; tile = p.stand; facing = Some p.facing }

let routes t : Checkpoints_expand.Place_routes.game =
  {
    place = (fun name -> Result.map spot (find t name));
    ride = Lift_stops.ride;
  }

let resolve_place t value ~field =
  match field with
  | None -> Result.map (fun p -> p.name) (find t value)
  | Some f -> Error (Printf.sprintf "a place has no %s" f)

let resolve_string value ~field =
  match field with
  | None -> Ok value
  | Some f -> Error (Printf.sprintf "a string has no %s" f)

let resolve t : Engine_expand.Fragment_calls.resolve =
 fun ~kind value ~field ->
  match kind with
  | "town" -> Towns.field t.towns value ~field
  | "place" -> resolve_place t value ~field
  | "string" -> resolve_string value ~field
  | other ->
      Error
        ("no parameter kind " ^ other
       ^ " (town, place, string, strings, number)")

let fly_maps () =
  Result.map
    (fun t -> List.map (fun (w : Towns.town) -> w.fly) (Towns.towns t.towns))
    (load ())
