open Json_field
module M = Waypoint_map

let default_camera_yaw_deg = 0.0
let default_duration_scale = 1.0
let min_positive = 0.0

let float_of_json ~where key = function
  | `Float v when Float.is_finite v -> Ok v
  | `Int v -> Ok (float_of_int v)
  | _ -> error "%s%s must be a finite number." where key

let float_field ~where key obj =
  let* raw = field ~where key obj in
  float_of_json ~where key raw

let float_opt ~where key obj =
  match find key obj with
  | None -> Ok None
  | Some raw ->
      let+ v = float_of_json ~where key raw in
      Some v

let positive_float ~where key v =
  if v > min_positive then Ok v
  else error "%s%s must be positive (got %g)." where key v

let non_empty_string ~where key obj =
  let* s = string ~where key obj in
  if String.length (String.trim s) > 0 then Ok s
  else error "%s%s must not be empty." where key

let parse_node_kind ~where = function
  | "spawn" -> Ok M.Spawn
  | "door" -> Ok M.Door
  | "corner" -> Ok M.Corner
  | "cutscene" -> Ok M.Cutscene
  | "trainer" -> Ok M.Trainer
  | "landmark" -> Ok M.Landmark
  | other -> error "%skind %S is not a valid node kind." where other

let parse_stop_mode ~where = function
  | "wall" -> Ok M.Wall
  | "dialog" -> Ok M.Dialog
  | "door" -> Ok M.Door
  | "trainer_pan" -> Ok M.Trainer_pan
  | "time" -> Ok M.Time
  | other -> error "%sstop %S is not a valid stop mode." where other

let parse_wall_slide ~where = function
  | "left" -> Ok M.Left
  | "right" -> Ok M.Right
  | "none" -> Ok M.None
  | other -> error "%swall_slide %S is not a valid wall slide." where other

let decode_pos ~where obj =
  let* raw = field ~where "pos" obj in
  match raw with
  | `List [ x_json; y_json ] ->
      let* x = float_of_json ~where "pos[0]" x_json in
      let+ y = float_of_json ~where "pos[1]" y_json in
      { M.x; y }
  | _ -> error "%spos must be a [x, y] pair of finite numbers." where

let decode_node ~where (id, raw) =
  if String.length (String.trim id) = 0 then
    error "%snodes contains an empty node id." where
  else
    let node_where = Printf.sprintf "%snodes.%s." where id in
    let* obj = as_object (Printf.sprintf "%snodes.%s" where id) raw in
    let* pos = decode_pos ~where:node_where obj in
    let* kind_str = string ~where:node_where "kind" obj in
    let+ kind = parse_node_kind ~where:node_where kind_str in
    { M.id; pos; kind }

let check_unique_nodes ~where nodes =
  let module S = Set.Make (String) in
  let step seen (node : M.node) =
    if S.mem node.id seen then error "%sduplicate node id %S." where node.id
    else Ok (S.add node.id seen)
  in
  let rec loop seen = function
    | [] -> Ok ()
    | n :: rest ->
        let* seen = step seen n in
        loop seen rest
  in
  loop S.empty nodes

let decode_nodes ~where obj =
  let* raw = field ~where "nodes" obj in
  let* pairs = as_object (where ^ "nodes") raw in
  let* nodes = map_list (decode_node ~where) pairs in
  let+ () = check_unique_nodes ~where nodes in
  nodes

let decode_reverse ~where obj =
  let* stop_opt = string_opt ~where "stop" obj in
  let* stop = map_option (parse_stop_mode ~where) stop_opt in
  let* ws_opt = string_opt ~where "wall_slide" obj in
  let* wall_slide = map_option (parse_wall_slide ~where) ws_opt in
  let* camera_yaw_deg = float_opt ~where "camera_yaw_deg" obj in
  let* raw_scale = float_opt ~where "duration_scale" obj in
  let* duration_scale =
    map_option (positive_float ~where "duration_scale") raw_scale
  in
  let+ heading_override = float_opt ~where "heading_override" obj in
  { M.stop; wall_slide; camera_yaw_deg; duration_scale; heading_override }

let lookup_node ~where field_name nodes id =
  match List.find_opt (fun (n : M.node) -> String.equal n.id id) nodes with
  | Some n -> Ok n
  | None -> error "%s%s references unknown node %S." where field_name id

let validate_reverse_zero_length ~where (edge : M.edge) =
  let rev_heading =
    Option.bind edge.reverse (fun (r : M.reverse_override) ->
        r.heading_override)
  in
  if (not edge.reversible) || Option.is_some rev_heading then Ok ()
  else
    error
      "%sreversible zero-length edge %S -> %S requires \
       reverse.heading_override."
      where edge.from_node edge.to_node

let validate_zero_length ~where (from_n : M.node) (to_n : M.node)
    (edge : M.edge) =
  if M.distance from_n.pos to_n.pos > min_positive then Ok ()
  else if Option.is_none edge.heading_override then
    error "%szero-length edge %S -> %S requires heading_override." where
      edge.from_node edge.to_node
  else validate_reverse_zero_length ~where edge

let decode_edge nodes ~where obj =
  let* from_node = string ~where "from" obj in
  let* to_node = string ~where "to" obj in
  let* from_n = lookup_node ~where "from" nodes from_node in
  let* to_n = lookup_node ~where "to" nodes to_node in
  let* reversible = bool_or ~where ~default:true "reversible" obj in
  let* stop_opt = string_opt ~where "stop" obj in
  let* stop =
    match stop_opt with None -> Ok M.Time | Some s -> parse_stop_mode ~where s
  in
  let* ws_opt = string_opt ~where "wall_slide" obj in
  let* wall_slide =
    match ws_opt with None -> Ok M.None | Some s -> parse_wall_slide ~where s
  in
  let* grass = bool_or ~where ~default:false "grass" obj in
  let* camera_yaw_deg = float_opt ~where "camera_yaw_deg" obj in
  let* raw_scale = float_opt ~where "duration_scale" obj in
  let* duration_scale =
    match raw_scale with
    | None -> Ok default_duration_scale
    | Some v -> positive_float ~where "duration_scale" v
  in
  let* heading_override = float_opt ~where "heading_override" obj in
  let* rev_obj = object_opt ~where "reverse" obj in
  let* reverse =
    map_option (decode_reverse ~where:(where ^ "reverse.")) rev_obj
  in
  let edge =
    {
      M.from_node;
      to_node;
      reversible;
      stop;
      wall_slide;
      grass;
      camera_yaw_deg;
      duration_scale;
      heading_override;
      reverse;
    }
  in
  let+ () = validate_zero_length ~where from_n to_n edge in
  edge

let decode_edges ~where nodes obj =
  let* raw = field ~where "edges" obj in
  match raw with
  | `List items ->
      mapi_list
        (fun i item ->
          let item_w = item_where where "edges" i in
          let* edge_obj = as_object item_w item in
          decode_edge nodes ~where:item_w edge_obj)
        items
  | _ -> error "%sedges must be a list." where

let check_format ~where obj =
  let* format = string ~where "format" obj in
  if String.equal format M.format_id then Ok format
  else error "%sunsupported format %S (expected %S)." where format M.format_id

let of_json ?(where = "") json =
  let* obj = as_object (if where = "" then "root" else where) json in
  let* format = check_format ~where obj in
  let* game = non_empty_string ~where "game" obj in
  let* area = non_empty_string ~where "area" obj in
  let* raw_ups = float_field ~where "units_per_sec" obj in
  let* units_per_sec = positive_float ~where "units_per_sec" raw_ups in
  let* yaw_opt = float_opt ~where "camera_yaw_deg" obj in
  let camera_yaw_deg = Option.value yaw_opt ~default:default_camera_yaw_deg in
  let* reference_source = string_opt ~where "reference_source" obj in
  let* nodes = decode_nodes ~where obj in
  let+ edges = decode_edges ~where nodes obj in
  {
    M.format;
    game;
    area;
    units_per_sec;
    camera_yaw_deg;
    reference_source;
    nodes;
    edges;
  }

let of_string ?(where = "") text =
  let* json = Repo_io.Json_file.of_string text in
  of_json ~where json

let of_file path =
  let where = Filename.basename path ^ ": " in
  let* json = Repo_io.Json_file.read path in
  of_json ~where json
