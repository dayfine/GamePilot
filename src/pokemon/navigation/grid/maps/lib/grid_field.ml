open Json_field

(* The record's fields were read right to left: [y] first. *)
let pos ~where obj =
  let* y = int ~where "y" obj in
  let+ x = int ~where "x" obj in
  { Tile_pos.x; y }

let pair where : Yojson.Safe.t -> (Tile_pos.t, string) result = function
  | `List [ `Int x; `Int y ] -> Ok { x; y }
  | _ -> error "%s is not [x, y]." where

let direction_named where name =
  match Direction.of_name name with
  | Some direction -> Ok direction
  | None -> error "%s \"%s\" is not north, east, south or west." where name

let direction ~where key obj =
  let* name = string ~where key obj in
  direction_named (where ^ key) name
