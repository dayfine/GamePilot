open Grid_geometry
open Grid_maps

type move = { map : string; from : Tile_pos.t; at : Tile_pos.t }
type t = move list

let none = []
let boulder_name = "pushable_boulder"
let is_boulder (o : Map_features.map_object) = o.object_name = boulder_name

let rec ahead tile d n =
  if n <= 0 then tile else ahead (Tile_pos.next tile d) d (n - 1)

let pushed t ~map ~player d tiles =
  let boulder = Tile_pos.next player d in
  let same (m : move) = m.map = map && Tile_pos.equal m.at boulder in
  let from =
    match List.find_opt same t with Some m -> m.from | None -> boulder
  in
  { map; from; at = ahead boulder d tiles }
  :: List.filter (fun m -> not (same m)) t

(* A boulder pushed onto a hole is gone for good ([HandleBoulderFallThroughHole]);
   the floor below needs no change, since the planner reads no hide flags. *)
let fell (map : Map_data.t) (m : move) =
  Grid.find map.tiles m.at = Some Tile_kind.Fall_hole

let object_tile t (map : Map_data.t) (o : Map_features.map_object) =
  let moved (m : move) =
    m.map = map.name && Tile_pos.equal m.from o.object_pos
  in
  if o.object_name <> boulder_name then Some o.object_pos
  else
    match List.find_opt moved t with
    | None -> Some o.object_pos
    | Some m -> if fell map m then None else Some m.at

let stays maps (m : move) =
  match Connected_maps.find maps m.map with
  | None -> false
  | Some i ->
      let map = Connected_maps.map maps i in
      fell map m
      || Option.is_some (Grid_planning.Gate_tiles.switch_with_button map m.at)

let back t maps = List.filter (stays maps) t
