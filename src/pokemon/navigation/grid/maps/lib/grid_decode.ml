open Json_field

(* The rows as strings of [width] characters; [what] says what a row holds. *)
let row_strings ~where ~key ~width ~what values =
  let row y : Yojson.Safe.t -> (string, string) result = function
    | `String text when String.length text = width -> Ok text
    | _ -> error "%s%s[%d] is not a string of %d %s." where key y width what
  in
  mapi_list row values

(* A grid from the rows, each character read by [cell row_where pos char],
   row by row from the top. *)
let grid_of_rows ~where ~key ~width lines cell =
  let row y line =
    let row_where = Printf.sprintf "%s%s[%d]" where key y in
    let+ cells =
      mapi_list
        (fun x char -> cell row_where { Tile_pos.x; y } char)
        (List.of_seq (String.to_seq line))
    in
    Array.of_list cells
  in
  let+ rows = mapi_list row lines in
  let rows = Array.of_list rows in
  Grid.init ~width ~height:(Array.length rows) (fun ({ x; y } : Tile_pos.t) ->
      rows.(y).(x))

let tile_cell row_where pos glyph =
  match Tile_kind.of_glyph glyph with
  | Some tile -> Ok tile
  | None ->
      error "%s has unknown glyph '%c' at %s." row_where glyph
        (Tile_pos.to_string pos)

let tile_rows ~where obj =
  let* tiles = field ~where "tiles" obj in
  match tiles with
  | `List [] -> error "%stiles has no rows." where
  | `List values -> Ok values
  | _ -> error "%stiles is not an array." where

let tiles ~where obj =
  let* values = tile_rows ~where obj in
  let* width =
    match values with
    | `String first :: _ when first <> "" -> Ok (String.length first)
    | _ -> error "%stiles[0] is not a string of glyphs." where
  in
  let* lines = row_strings ~where ~key:"tiles" ~width ~what:"glyphs" values in
  grid_of_rows ~where ~key:"tiles" ~width lines tile_cell

let hex_digits = "0123456789abcdef"

let level_cell row_where pos digit =
  match String.index_opt hex_digits digit with
  | Some level -> Ok level
  | None ->
      error "%s has '%c' at %s, not a hex digit (0-9, a-f)." row_where digit
        (Tile_pos.to_string pos)

let elevation_rows ~where ~width ~height values =
  let rows = List.length values in
  if rows <> height then
    error "%selevation has %d rows, not the tiles' %d." where rows height
  else
    let* lines =
      row_strings ~where ~key:"elevation" ~width ~what:"hex digits" values
    in
    grid_of_rows ~where ~key:"elevation" ~width lines level_cell

let elevation ~where ~width ~height obj =
  let* values = list_opt ~where "elevation" obj in
  map_option (elevation_rows ~where ~width ~height) values
