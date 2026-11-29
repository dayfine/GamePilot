open Json_field

let string_map pairs =
  List.fold_left
    (fun map (k, v) -> Map_data.String_map.add k v map)
    Map_data.String_map.empty pairs

let keyed key items = string_map (List.map (fun item -> (key item, item)) items)

let with_patches tiles patches =
  List.fold_left
    (fun tiles (patch : Map_features.patch) ->
      Grid.set tiles patch.patch_pos patch.tile)
    tiles patches

(* The fields are read in the order the decoder that raised read them (the
   record's last field first), so a map with two bad fields reports the same
   one. *)
let gate_tables ~where root =
  let* switches = Gate_decode.switches ~where root in
  let+ gates = Gate_decode.gates ~where root in
  ( keyed (fun (gate : Map_gates.gate) -> gate.gate_id) gates,
    keyed (fun (switch : Map_gates.switch) -> switch.switch_name) switches )

let flag_set_map sets =
  string_map
    (List.map
       (fun (name, flags) -> (name, Map_data.String_set.of_list flags))
       sets)

(* The map's tables and lists, read before its head fields. *)
type features = {
  points : Tile_pos.t Map_data.String_map.t;
  regions : Tile_pos.t list Map_data.String_map.t;
  warps : Map_features.warp list;
  objects : Map_features.map_object list;
  hidden_items : Map_features.hidden_item list;
  triggers : Map_features.trigger list;
  flag_sets : Map_data.String_set.t Map_data.String_map.t;
  connections : Map_features.connection list;
  gates : Map_gates.gate Map_data.String_map.t;
  switches : Map_gates.switch Map_data.String_map.t;
}

let read_features ~where root =
  let* gates, switches = gate_tables ~where root in
  let* connections = Feature_decode.connections ~where root in
  let* flag_sets = Feature_decode.flag_sets ~where root in
  let* triggers = Feature_decode.triggers ~where root in
  let* hidden_items = Feature_decode.hidden_items ~where root in
  let* objects = Feature_decode.objects ~where root in
  let* warps = Feature_decode.warps ~where root in
  let* regions = Feature_decode.regions ~where root in
  let+ points = Feature_decode.points ~where root in
  {
    points = string_map points;
    regions = string_map regions;
    warps;
    objects;
    hidden_items;
    triggers;
    flag_sets = flag_set_map flag_sets;
    connections;
    gates;
    switches;
  }

let read ~where root : (Map_data.t, string) result =
  let* tiles = Grid_decode.tiles ~where root in
  let* patches = Feature_decode.patches ~where root in
  let width = Grid.width tiles and height = Grid.height tiles in
  let* f = read_features ~where root in
  let* elevation = Grid_decode.elevation ~where ~width ~height root in
  let* allow_running = bool_or ~where ~default:true "allow_running" root in
  let* world = Feature_decode.world ~where root in
  let* source = Feature_decode.source ~where root in
  let+ name = string ~where "name" root in
  {
    Map_data.name;
    source;
    world;
    allow_running;
    tiles;
    elevation;
    points = f.points;
    regions = f.regions;
    warps = f.warps;
    objects = f.objects;
    hidden_items = f.hidden_items;
    triggers = f.triggers;
    flag_sets = f.flag_sets;
    connections = f.connections;
    patches;
    gates = f.gates;
    switches = f.switches;
  }

let parse ~source_name json =
  let where = source_name ^ ": " in
  let* v1 = Runtime_format.to_v1 ~where json in
  let* root = as_object source_name v1 in
  let* map = read ~where root in
  let* () = Map_checks.places_inside ~where map in
  let map = { map with tiles = with_patches map.tiles map.patches } in
  let+ () = Map_checks.gates_fit ~where map in
  map

let of_string ~source_name text =
  match Yojson.Safe.from_string text with
  | json -> parse ~source_name json
  | exception Yojson.Json_error message -> Error (source_name ^ ": " ^ message)

let load path =
  match In_channel.with_open_bin path In_channel.input_all with
  | text -> of_string ~source_name:path text
  | exception Sys_error message -> Error message

let runtime_dir maps_dir = Filename.concat maps_dir "runtime"
let json_suffix = ".json"

let runtime_path ~maps_dir name =
  Filename.concat (runtime_dir maps_dir) (name ^ json_suffix)

let runtime_names ~maps_dir =
  Sys.readdir (runtime_dir maps_dir)
  |> Array.to_list
  |> List.filter_map (fun file ->
         if Filename.check_suffix file json_suffix then
           Some (Filename.chop_suffix file json_suffix)
         else None)
  |> List.sort String.compare

let load_runtime ~maps_dir name = load (runtime_path ~maps_dir name)
