module J = Json_field

type town = {
  name : string;
  cell : Grid_geometry.Tile_pos.t;
  landing : Pokemon_engine.Pose.observed;
}

type t = { columns : int; rows : int; towns : town list }

(* pokefirered src/field_effect.c, FlyInFieldEffect_End: the player gets off
   the bird turned south. *)
let landing_facing = Grid_geometry.Direction.South
let asset = "src/games/pokemon/frlg/assets/kanto_fly_towns.json"
let ( let* ) = J.( let* )
let ( let+ ) = J.( let+ )

let tile ~where key obj : (Grid_geometry.Tile_pos.t, string) result =
  let* value = J.field ~where key obj in
  match value with
  | `List [ `Int x; `Int y ] -> Ok { Grid_geometry.Tile_pos.x; y }
  | _ -> J.error "%s%s is not [x, y]." where key

(* Each record's fields are read last field first, the order in which the
   decoder that raised read them. *)
let town i json =
  let where = J.item_where "kanto_fly_towns.json: " "towns" i in
  let* obj = J.as_object where json in
  let* landing = J.field ~where "landing" obj in
  let* landing = J.as_object where landing in
  let* at_tile = tile ~where "tile" landing in
  let* at_map = J.string ~where "map" landing in
  let* cell = tile ~where "cell" obj in
  let+ name = J.string ~where "name" obj in
  {
    name;
    cell;
    landing =
      { Pokemon_engine.Pose.at_map; at_tile; faces = Some landing_facing };
  }

let parse json =
  let where = "kanto_fly_towns.json: " in
  let* obj = J.as_object where json in
  let* towns = J.list_opt ~where "towns" obj in
  let* towns = J.mapi_list town (Option.value towns ~default:[]) in
  let* rows = J.int ~where "rows" obj in
  let+ columns = J.int ~where "columns" obj in
  { columns; rows; towns }

let read () = Result.bind (Repo_io.Repo_files.read_json asset) parse
let table = lazy (read ())
let load () = Lazy.force table
let find t name = List.find_opt (fun town -> town.name = name) t.towns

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

let cursor_presses town =
  Wire.press ~hold_ms:to_corner_ms ~cooldown_ms:cursor_release_ms
    [ Wire.Up; Wire.Left ]
  :: (taps Wire.Right town.cell.x @ taps Wire.Down town.cell.y)
