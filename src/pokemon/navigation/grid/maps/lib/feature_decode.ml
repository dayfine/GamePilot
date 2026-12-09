open Json_field
open Grid_field
open Map_features

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them, so a record with two bad fields reports the
   same one. *)

let source ~where obj =
  let where_source = where ^ "source" in
  let* value = field ~where "source" obj in
  let* fields = as_object where_source value in
  let read key = string ~where:(where_source ^ ".") key fields in
  let* date = read "date" in
  let* revision = read "revision" in
  let+ decomp_file = read "decomp_file" in
  { decomp_file; revision; date }

let world ~where obj =
  let* world = object_opt ~where "world" obj in
  map_option
    (fun fields ->
      let where = where ^ "world." in
      let* offset = pos ~where fields in
      let+ world_name = string ~where "name" fields in
      { world_name; offset })
    world

let points ~where obj =
  let* points = entries ~where "points" obj in
  map_list
    (fun (name, value) ->
      let+ tile = pair (Printf.sprintf "%spoints.%s" where name) value in
      (name, tile))
    points

let region where : Yojson.Safe.t -> (Tile_pos.t list, string) result = function
  | `List (_ :: _ as tiles) ->
      mapi_list
        (fun i tile -> pair (Printf.sprintf "%s[%d]" where i) tile)
        tiles
  | _ -> error "%s is not a non-empty list of [x, y]." where

let regions ~where obj =
  let* regions = entries ~where "regions" obj in
  map_list
    (fun (name, value) ->
      let+ tiles = region (Printf.sprintf "%sregions.%s" where name) value in
      (name, tiles))
    regions

let flag_sets ~where obj =
  let* sets = entries ~where "flag_sets" obj in
  map_list
    (fun (name, value) ->
      let+ flags = strings (Printf.sprintf "%sflag_sets.%s" where name) value in
      (name, flags))
    sets

let warp_entries =
  [
    ("walk_into", Walk_into);
    ("step_on", Step_on);
    ("cave_entrance", Cave_entrance);
  ]
  @ List.map (fun d -> ("walk_" ^ Direction.name d, Walk d)) Direction.all

let named_entry ~where name =
  match List.assoc_opt name warp_entries with
  | Some entry -> Ok entry
  | None ->
      error
        "%senter \"%s\" is not walk_into, step_on, cave_entrance or \
         walk_<direction>."
        where name

let warp_entry ~where obj =
  let* name = string_opt ~where "enter" obj in
  Option.fold ~none:(Ok Walk_into) ~some:(named_entry ~where) name

let destination ~where obj =
  match (has "to_map" obj, has "to_point" obj) with
  | false, false -> Ok None
  | true, true ->
      let* to_point = string ~where "to_point" obj in
      let+ to_map = string ~where "to_map" obj in
      Some { to_map; to_point }
  | true, false -> error "%sto_point is missing." where
  | false, true -> error "%sto_map is missing." where

let warp ~where obj =
  let* one_way = bool_or ~where ~default:false "one_way" obj in
  let* destination = destination ~where obj in
  let* enter = warp_entry ~where obj in
  let+ warp_pos = pos ~where obj in
  { warp_pos; enter; destination; one_way }

let warps ~where obj = records ~where "warps" obj warp

let object_kind ~where obj =
  let* kind = string ~where "kind" obj in
  match kind with
  | "npc" -> Ok Npc
  | "item" -> Ok Item
  | "sign" -> Ok Sign_object
  | kind -> error "%skind \"%s\" is not npc, item or sign." where kind

let box ~where obj =
  let corner x_key y_key =
    let* y = int ~where y_key obj in
    let+ x = int ~where x_key obj in
    { Tile_pos.x; y }
  in
  let* top_left = corner "x0" "y0" in
  let* bottom_right = corner "x1" "y1" in
  if top_left.x > bottom_right.x || top_left.y > bottom_right.y then
    error "%s is not a box (x0 <= x1, y0 <= y1)."
      (String.sub where 0 (String.length where - 1))
  else Ok { top_left; bottom_right }

let look ~where i : Yojson.Safe.t -> (Direction.t, string) result =
  let at = Printf.sprintf "%slooks[%d]" where i in
  function
  | `String name -> direction_named at name
  | _ -> error "%s is not a string." at

let looks ~where ~facing obj =
  let* names = list_opt ~where "looks" obj in
  match (names, facing) with
  | Some names, _ -> mapi_list (look ~where) names
  | None, Some facing -> Ok [ facing ]
  | None, None ->
      error "%slooks is missing, and the object has no facing." where

let trainer ~where ~facing obj =
  let* sight = int ~where "sight" obj in
  if sight < 1 then error "%ssight %d is not at least 1." where sight
  else
    let+ looks = looks ~where ~facing obj in
    { sight; looks }

let map_object_parts ~where ~facing obj =
  let sub key read =
    let* fields = object_opt ~where key obj in
    map_option (read ~where:(where ^ key ^ ".")) fields
  in
  let* script = string_opt ~where "source_script" obj in
  let* hide_flag = string_opt ~where "hide_flag" obj in
  let* trainer = sub "trainer" (trainer ~facing) in
  let* wander = sub "wander" box in
  let+ wander_loop = bool_or ~where ~default:false "wander_loop" obj in
  (script, hide_flag, trainer, wander, wander_loop)

let map_object ~where obj =
  let* facing =
    if has "facing" obj then
      Result.map Option.some (direction ~where "facing" obj)
    else Ok None
  in
  let* script, hide_flag, trainer, wander, wander_loop =
    map_object_parts ~where ~facing obj
  in
  let* object_pos = pos ~where obj in
  let* kind = object_kind ~where obj in
  let+ object_name = string ~where "name" obj in
  {
    object_name;
    kind;
    object_pos;
    facing;
    wander;
    wander_loop;
    trainer;
    hide_flag;
    script;
  }

let objects ~where obj = records ~where "objects" obj map_object

let hidden_item ~where obj : (hidden_item, string) result =
  let* hidden_pos = pos ~where obj in
  let+ hidden_flag = string ~where "flag" obj in
  { hidden_flag; hidden_pos }

let hidden_items ~where obj = records ~where "hidden_items" obj hidden_item

let trigger ~where obj =
  let box_where = where ^ "box" in
  let* story_when = string_opt ~where "when" obj in
  let* box_value = field ~where "box" obj in
  let* box_fields = as_object box_where box_value in
  let* box = box ~where:(box_where ^ ".") box_fields in
  let+ trigger_name = string ~where "name" obj in
  { trigger_name; box; story_when }

let triggers ~where obj = records ~where "triggers" obj trigger

let connection ~where obj =
  let* shift = int ~where "offset" obj in
  let* connected_map = string ~where "to_map" obj in
  let+ side = direction ~where "side" obj in
  { side; connected_map; shift }

let connections ~where obj = records ~where "connections" obj connection

let patch ~where obj =
  let* glyph = string ~where "glyph" obj in
  let tile =
    match glyph with
    | _ when String.length glyph <> 1 -> None
    | _ -> Tile_kind.of_glyph glyph.[0]
  in
  match tile with
  | Some tile ->
      let* measured_by = string ~where "measured_by" obj in
      let+ patch_pos = pos ~where obj in
      { patch_pos; tile; measured_by }
  | None -> error "%sglyph \"%s\" is not a tile glyph." where glyph

let patches ~where obj = records ~where "patches" obj patch
