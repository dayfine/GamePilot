module J = Json_field

type town = {
  name : string;
  region : string;
  cell : Grid_geometry.Tile_pos.t;
  landing : Pokemon_engine.Pose.observed;
}

type t = { columns : int; rows : int; towns : town list }

(* pokefirered src/field_effect.c, FlyInFieldEffect_End: the player gets off
   the bird turned south. *)
let landing_facing = Grid_geometry.Direction.South
let asset = "src/games/pokemon/frlg/assets/fly_towns.json"
let file = "fly_towns.json: "
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

let tile ~where key obj : (Grid_geometry.Tile_pos.t, string) result =
  let* value = J.field ~where key obj in
  match value with
  | `List [ `Int x; `Int y ] -> Ok { Grid_geometry.Tile_pos.x; y }
  | _ -> J.error "%s%s is not [x, y]." where key

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them. *)
let town ~region ~region_where i json =
  let where = J.item_where region_where "towns" i in
  let* obj = J.as_object where json in
  let* landing = J.field ~where "landing" obj in
  let* landing = J.as_object where landing in
  let* at_tile = tile ~where "tile" landing in
  let* at_map = J.string ~where "map" landing in
  let* cell = tile ~where "cell" obj in
  let+ name = J.string ~where "name" obj in
  {
    name;
    region;
    cell;
    landing =
      { Pokemon_engine.Pose.at_map; at_tile; faces = Some landing_facing };
  }

(* A region map's towns, each told its region's name. *)
let region_towns r json =
  let where = J.item_where file "regions" r in
  let* obj = J.as_object where json in
  let* towns = J.list_opt ~where "towns" obj in
  let* region = J.string ~where "name" obj in
  J.mapi_list
    (town ~region ~region_where:where)
    (Option.value towns ~default:[])

let parse json =
  let where = file in
  let* obj = J.as_object where json in
  let* regions = J.list_opt ~where "regions" obj in
  let* towns = J.mapi_list region_towns (Option.value regions ~default:[]) in
  let towns = List.concat towns in
  let* rows = J.int ~where "rows" obj in
  let+ columns = J.int ~where "columns" obj in
  { columns; rows; towns }

let read () = Result.bind (Repo_io.Repo_files.read_json asset) parse
let table = lazy (read ())
let load () = Lazy.force table
let find t name = List.find_opt (fun town -> town.name = name) t.towns
let same_region a b = a.region = b.region

(* A cursor step takes 4 frames; the release lets it stop. Up-left to the
   corner: 21 cells at 4 frames is 1.4 s. *)
let cursor_tap_ms = 80
let cursor_release_ms = 170
let to_corner_ms = 3000

let taps button n =
  let tap =
    Wire.press ~hold_ms:cursor_tap_ms ~cooldown_ms:cursor_release_ms [ button ]
  in
  List.init n (fun _ -> tap)

(* Taps along one axis: [toward] for a positive [delta], [away] for a
   negative one. *)
let axis_taps ~toward ~away delta =
  if delta >= 0 then taps toward delta else taps away (-delta)

let relative_presses (from : Grid_geometry.Tile_pos.t) town =
  axis_taps ~toward:Wire.Right ~away:Wire.Left (town.cell.x - from.x)
  @ axis_taps ~toward:Wire.Down ~away:Wire.Up (town.cell.y - from.y)

(* With [from], left or right, then up or down: a wrong [from] lands the
   cursor on the wrong cell. Without it, the corner is (0, 0) on every
   region's map. *)
let cursor_presses ?from town =
  match from with
  | Some from -> relative_presses from town
  | None ->
      Wire.press ~hold_ms:to_corner_ms ~cooldown_ms:cursor_release_ms
        [ Wire.Up; Wire.Left ]
      :: relative_presses { Grid_geometry.Tile_pos.x = 0; y = 0 } town
