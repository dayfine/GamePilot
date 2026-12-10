(* Why cells, not a template: Potion and Super Potion are the same bottle in
   other colours. Only an item's own cells count, so the lit row's yellow and
   the battle behind it don't; one gain (0.85 to 1.18) absorbs the capture
   card's brightness. Potion, Super Potion, Revive and Ether come from a 1080p
   capture of Violet's Bag; Full Heal from a 640-wide Scarlet frame scaled
   up; Antidote from a 1080p capture of Violet's Medicine pocket. *)

module F = Json_field

type item = Potion | Super_potion | Revive | Full_heal | Antidote | Ether

let all = [ Potion; Super_potion; Revive; Full_heal; Antidote; Ether ]

let item_name = function
  | Potion -> "potion"
  | Super_potion -> "super_potion"
  | Revive -> "revive"
  | Full_heal -> "full_heal"
  | Antidote -> "antidote"
  | Ether -> "ether"

type cell = { row : int; col : int; rgb : Wire.rgb }
type t = (item * cell list) list

let asset = "src/games/pokemon/sv/assets/battle-bag/item-icons.json"

(* Row 0's first cell (1080p); the grid's cells [cell] px apart, row [r]'s
   [r * row_step] lower (the list's rows, {!Battle_bag}). *)
type grid = {
  x : int;
  y : int;
  cell : int;
  cols : int;
  cell_rows : int;
  row_step : int;
}

let grid =
  { x = 283; y = 194; cell = 8; cols = 4; cell_rows = 6; row_step = 81 }

let cell_id ~row i j = Printf.sprintf "sv.battle_bag.icon%d.%d.%d" row i j

let cell_box r i j : Switch.Native_box.t =
  {
    x = grid.x + (j * grid.cell);
    y = grid.y + (r * grid.row_step) + (i * grid.cell);
    w = grid.cell;
    h = grid.cell;
  }

let grid_cells =
  List.concat
    (List.init grid.cell_rows (fun i -> List.init grid.cols (fun j -> (i, j))))

let row_probes ~picture r =
  List.concat_map
    (fun (i, j) ->
      Switch.Box_color.probe ~picture ~id:(cell_id ~row:r i j) (cell_box r i j))
    grid_cells

let probes ~picture =
  List.concat_map (row_probes ~picture) (List.init Battle_bag.rows Fun.id)

let ( let* ) = F.( let* )

let number = function
  | `Int n -> Some (float_of_int n)
  | `Float f -> Some f
  | _ -> None

let rgb ~where = function
  | `List [ r; g; b ] -> (
      match (number r, number g, number b) with
      | Some r, Some g, Some b -> Ok { Wire.r; g; b }
      | _ -> F.error "%srgb must be three numbers." where)
  | _ -> F.error "%srgb must be three numbers." where

let cell ~where fields =
  let* row = F.int ~where "row" fields in
  let* col = F.int ~where "col" fields in
  let* rgb_json = F.field ~where "rgb" fields in
  let* rgb = rgb ~where rgb_json in
  if row < 0 || row >= grid.cell_rows || col < 0 || col >= grid.cols then
    F.error "%scell (%d, %d) is off the grid." where row col
  else Ok { row; col; rgb }

let item_of_name ~where name =
  match List.find_opt (fun i -> item_name i = name) all with
  | Some i -> Ok i
  | None -> F.error "%sitem %s has no icon reader." where name

let entry ~where fields =
  let* name = F.string ~where "item" fields in
  let* item = item_of_name ~where name in
  let* cells = F.records ~where "cells" fields cell in
  if cells = [] then F.error "%sitem %s has no cell." where name
  else Ok (item, cells)

let of_json json =
  let where = asset ^ ": " in
  let* fields = F.as_object where json in
  F.records ~where "items" fields entry

let items t = List.map fst t

let recorded t item =
  match List.assoc_opt item t with
  | None -> []
  | Some cells -> List.map (fun c -> ((c.row, c.col), c.rgb)) cells

let read_cell m r (c : cell) =
  Option.map
    (fun (s : Switch.Box_color.stats) -> (s.mean, c.rgb))
    (Switch.Box_color.read m (cell_id ~row:r c.row c.col))

(* The gain that brings the row's cells nearest the record, held to a capture
   card's likely range. *)
type gain_limits = { lo : float; hi : float }

let gain_limits = { lo = 0.85; hi = 1.18 }

let dot (a : Wire.rgb) (b : Wire.rgb) =
  (a.r *. b.r) +. (a.g *. b.g) +. (a.b *. b.b)

let gain pairs =
  let num = List.fold_left (fun s (x, rec_) -> s +. dot x rec_) 0. pairs
  and den = List.fold_left (fun s (x, _) -> s +. dot x x) 0. pairs in
  if den <= 0. then 1.
  else Float.min gain_limits.hi (Float.max gain_limits.lo (num /. den))

let colour_distance g (x : Wire.rgb) (rec_ : Wire.rgb) =
  let d a b = (g *. a) -. b in
  Float.sqrt
    ((d x.r rec_.r ** 2.) +. (d x.g rec_.g ** 2.) +. (d x.b rec_.b ** 2.))

let item_distance m r cells =
  let pairs = List.filter_map (read_cell m r) cells in
  if List.length pairs <> List.length cells then None
  else
    let g = gain pairs in
    let total =
      List.fold_left (fun s (x, rec_) -> s +. colour_distance g x rec_) 0. pairs
    in
    Some (total /. float_of_int (List.length pairs))

let distances t m r =
  List.filter_map
    (fun (item, cells) ->
      Option.map (fun d -> (item, d)) (item_distance m r cells))
    t
  |> List.sort (fun (_, a) (_, b) -> Float.compare a b)

let max_distance = 36.
let min_margin = 10.

let read_row t m r =
  match distances t m r with
  | (item, d) :: rest when d <= max_distance -> (
      match rest with
      | (_, next) :: _ when next -. d < min_margin -> None
      | _ -> Some item)
  | _ -> None
