open Json_field

type format = V1 | V2

let v1_name = "pokesim-runtime-map/1"
let v2_name = "pokesim-runtime-map/2"

(* v2's typed object lists, in the order v1's one list gets them. *)
let object_groups = [ "npcs"; "items"; "signs"; "interactables" ]
let positioned_sections = [ "warps"; "patches"; "coord_events"; "hidden_items" ]

let without keys (obj : obj) =
  List.filter (fun (k, _) -> not (List.mem k keys)) obj

let int32_min = -0x8000_0000
let int32_max = 0x7FFF_FFFF

let coordinate where : Yojson.Safe.t option -> (int, string) result = function
  | None -> error "%s is missing." where
  | Some (`Int n) when n >= int32_min && n <= int32_max -> Ok n
  | Some (`Int _) -> error "%s does not fit a native coordinate." where
  | Some _ -> error "%s is not an integer." where

(* [keys] are the v1 field names of a position and its v2 pair name. The
   record's fields were read right to left: [y] first. *)
let position format ~where (x_key, y_key, pair_key) obj :
    (Tile_pos.t, string) result =
  match (format, find pair_key obj) with
  | V1, Some _ -> error "%s%s is not a v1 coordinate field." where pair_key
  | V1, None ->
      let* y = coordinate (where ^ y_key) (find y_key obj) in
      let+ x = coordinate (where ^ x_key) (find x_key obj) in
      { Tile_pos.x; y }
  | V2, Some (`List [ x; y ]) when not (has x_key obj || has y_key obj) ->
      let at i = Printf.sprintf "%s%s[%d]" where pair_key i in
      let* y = coordinate (at 1) (Some y) in
      let+ x = coordinate (at 0) (Some x) in
      { Tile_pos.x; y }
  | V2, Some (`List _) when not (has x_key obj || has y_key obj) ->
      error "%s%s requires exactly two integers." where pair_key
  | V2, _ -> error "%s%s requires only the v2 coordinate pair." where pair_key

let v1_box obj (low : Tile_pos.t) (high : Tile_pos.t) =
  without [ "x0"; "y0"; "x1"; "y1"; "min"; "max" ] obj
  @ [
      ("x0", `Int low.x);
      ("y0", `Int low.y);
      ("x1", `Int high.x);
      ("y1", `Int high.y);
    ]

let wander format ~where value : (Yojson.Safe.t, string) result =
  let* obj = as_object where value in
  let* low = position format ~where ("x0", "y0", "min") obj in
  let* high = position format ~where ("x1", "y1", "max") obj in
  if format = V2 && (low.x > high.x || low.y > high.y) then
    error "%smust have inclusive min <= max bounds." where
  else Ok (`Assoc (v1_box obj low high))

let record format ~where value =
  let* obj = as_object where value in
  let+ pos = position format ~where ("x", "y", "coord") obj in
  without [ "x"; "y"; "coord" ] obj @ [ ("x", `Int pos.x); ("y", `Int pos.y) ]

let set key value obj = without [ key ] obj @ [ (key, value) ]

let pickup_name ~where obj =
  match find "source_event" obj with
  | Some event ->
      let* index = coordinate (where ^ "source_event") (Some event) in
      if index < 0 then error "%ssource_event must be nonnegative." where
      else if has "name" obj then Ok obj
      else Ok (set "name" (`String (Printf.sprintf "item_%d" index)) obj)
  | None when has "name" obj -> Ok obj
  | None -> error "%sunnamed pickup requires source_event." where

let pickup_item ~where obj =
  match find "item" obj with
  | Some (`String item) when item <> "" -> Ok ()
  | _ -> error "%sitem must be a nonempty string." where

(* A v2 pickup's defaults: quantity 1 and the name [item_<source_event>],
   without changing an authored name or count. *)
let pickup ~where obj =
  let* () = pickup_item ~where obj in
  let* obj = pickup_name ~where obj in
  match find "quantity" obj with
  | None -> Ok (set "quantity" (`Int 1) obj)
  | Some (`Int n) when n > 0 -> Ok obj
  | Some _ -> error "%squantity must be a positive integer." where

(* One leg of a pacing person's [path]: [direction, tiles]. *)
let path_leg ~where i : Yojson.Safe.t -> (Direction.t * int, string) result =
  let at = Printf.sprintf "%spath[%d]" where i in
  function
  | `List [ `String name; `Int tiles ] when tiles >= 0 -> (
      match Direction.of_name name with
      | Some d -> Ok (d, tiles)
      | None -> error "%s: %s is not a direction." at name)
  | _ -> error "%s requires a direction and a tile count." at

(* The tiles a [path] crosses from [start]: its bounds, low corner first. *)
let path_bounds (start : Tile_pos.t) legs =
  let rec walk (low, high) here = function
    | [] -> (low, high)
    | (_, 0) :: rest -> walk (low, high) here rest
    | (d, n) :: rest ->
        let next = Tile_pos.next here d in
        let low =
          { Tile_pos.x = min low.Tile_pos.x next.x; y = min low.y next.y }
        and high =
          { Tile_pos.x = max high.Tile_pos.x next.x; y = max high.y next.y }
        in
        walk (low, high) next ((d, n - 1) :: rest)
  in
  walk (start, start) start legs

(* A v2 person who paces a loop ([path], legs of [direction, tiles] from their
   tile, as PokemonSimulation's runtime maps write a movement script) may stand
   anywhere on it: v1 has no path, so their wander box is its bounds, marked
   ["wander_loop"] (they walk its edge). *)
let path_wander ~where obj =
  match (find "path" obj, find "wander" obj) with
  | Some (`List legs), None ->
      let* start = position V1 ~where ("x", "y", "coord") obj in
      let+ legs = mapi_list (path_leg ~where) legs in
      let low, high = path_bounds start legs in
      without [ "path" ] obj
      |> set "wander" (`Assoc (v1_box [] low high))
      |> set "wander_loop" (`Bool true)
  | Some (`List _), Some _ -> error "%shas both a path and a wander box." where
  | Some _, _ -> error "%spath must be an array." where
  | None, _ -> Ok obj

let kind_of_group = function "npcs" -> "npc" | "signs" -> "sign" | _ -> "item"

let check_group_rules group ~where obj =
  let has_reward = has "item" obj || has "quantity" obj in
  match group with
  | "interactables" -> (
      let action =
        match find "interaction" obj with
        | Some (`Assoc interaction) -> find "kind" interaction
        | _ -> None
      in
      match action with
      | Some (`String kind) when kind <> "" && not has_reward -> Ok ()
      | _ -> error "%srequires an interaction without an item reward." where)
  | "items" when has "interaction" obj ->
      error "%sinteractions belong in interactables." where
  | _ -> Ok ()

let with_kind format group ~where obj =
  match format with
  | V1 -> Ok obj
  | V2 when has "kind" obj ->
      error "%skind is redundant in v2 typed arrays." where
  | V2 -> Ok (obj @ [ ("kind", `String (kind_of_group group)) ])

(* One v2 group's records (or v1's "objects"), in v1 form. *)
let group_records format group ~where items =
  let one i value =
    let where = item_where where group i in
    let* obj = record format ~where value in
    let* obj = with_kind format group ~where obj in
    let* () = check_group_rules group ~where obj in
    let* obj =
      if group = "items" && (has "item" obj || has "quantity" obj) then
        pickup ~where obj
      else Ok obj
    in
    match find "wander" obj with
    | Some box when not (has "path" obj) ->
        let+ box = wander format ~where:(where ^ "wander.") box in
        `Assoc (set "wander" box obj)
    | Some _ | None ->
        Result.map (fun obj -> `Assoc obj) (path_wander ~where obj)
  in
  mapi_list one items

let array where : Yojson.Safe.t -> (Yojson.Safe.t list, string) result =
  function
  | `List items -> Ok items
  | _ -> error "%s must be an array." where

let v1_objects ~where root =
  let* () =
    iter_list
      (fun group ->
        if has group root then
          error "%s%s is not a v1 object section." where group
        else Ok ())
      object_groups
  in
  map_option
    (fun value ->
      let* items = array (where ^ "objects") value in
      group_records V1 "objects" ~where items)
    (find "objects" root)

let present_groups ~where root present =
  let group_of name =
    let* items = array (where ^ name) (List.assoc name root) in
    group_records V2 name ~where items
  in
  let+ groups = map_list group_of present in
  Some (List.concat groups)

let v2_objects ~where root =
  let present = List.filter (fun group -> has group root) object_groups in
  if has "objects" root then
    error "%sobjects cannot be combined with v2 typed arrays." where
  else if present = [] then Ok None
  else present_groups ~where root present

let read_format ~where root =
  match find "format" root with
  | None -> Ok V1
  | Some (`String name) when name = v1_name -> Ok V1
  | Some (`String name) when name = v2_name -> Ok V2
  | Some _ -> error "%sformat is unsupported." where

let section_records format ~where name value : (Yojson.Safe.t, string) result =
  let one i item =
    let+ fields = record format ~where:(item_where where name i) item in
    `Assoc fields
  in
  let* items = array (where ^ name) value in
  let+ records = mapi_list one items in
  `List records

let section format ~where root name =
  map_option
    (fun value ->
      let+ records = section_records format ~where name value in
      (name, records))
    (find name root)

let to_v1 ~where json =
  let* root = as_object where json in
  let* format = read_format ~where root in
  let* objects =
    match format with
    | V1 -> v1_objects ~where root
    | V2 -> v2_objects ~where root
  in
  let kept =
    without
      (("format" :: "objects" :: object_groups) @ positioned_sections)
      root
  in
  let objects =
    Option.to_list (Option.map (fun list -> ("objects", `List list)) objects)
  in
  let+ sections = map_list (section format ~where root) positioned_sections in
  `Assoc (kept @ objects @ List.filter_map Fun.id sections)
