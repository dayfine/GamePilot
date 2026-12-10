open Grid_geometry

type image = { width : int; height : int; pixels : string }
type read = { scrolled : bool; boulder_moved : bool }

let screen_id = "boulder_press.screen"
let gba_width = 240
let gba_height = 160

let probes =
  [
    Wire.gray_pixels_probe ~id:screen_id
      ~box:
        (Frlg_readers.Game_pixels.box
           {
             x = 0.;
             y = 0.;
             w = float_of_int gba_width;
             h = float_of_int gba_height;
           })
      ~delivery:Every;
  ]

let screen m =
  match Effects.probe m screen_id with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      Some { width; height; pixels }
  | _ -> None

let wall_tap_moved_rmsd = 20.
let boulder_moved_rmsd = 30.
let still_rmsd = 6.

(* A gray change stands for the same change on each of three channels. *)
let channels = 3
let colour_scale = sqrt (float_of_int channels)
let pixel i x y = Char.code i.pixels.[(y * i.width) + x]

let rmsd a b ~x ~y ~w ~h =
  let x0 = max 0 x and y0 = max 0 y in
  let x1 = min (min a.width b.width) (x + w)
  and y1 = min (min a.height b.height) (y + h) in
  let sum = ref 0. and n = ref 0 in
  for yy = y0 to y1 - 1 do
    for xx = x0 to x1 - 1 do
      let d = float_of_int (pixel a xx yy - pixel b xx yy) in
      sum := !sum +. (d *. d);
      incr n
    done
  done;
  if !n = 0 then 0. else colour_scale *. sqrt (!sum /. float_of_int !n)

(* Four disjoint edge strips: top, bottom, and the middle halves of left and
   right. Keeping them disjoint ensures a single NPC turning in a corner only
   affects one band, while a map scroll along a cave's flat border still
   changes at least two bands. *)
let edge_bands i =
  let w = i.width / 4 and h = i.height / 4 in
  let mid_h = i.height - (2 * h) in
  [
    (0, 0, i.width, h);
    (0, i.height - h, i.width, h);
    (0, h, w, mid_h);
    (i.width - w, h, w, mid_h);
  ]

(* How many disjoint edge bands a scroll changes, at least: two, so a flat
   border on one or two edges (e.g. Victory Road 2F's south wall) still reads
   as a walk while a corner NPC only hits one. *)
let scrolled_quarters = 2

let tap_scroll_change before after =
  edge_bands before
  |> List.map (fun (x, y, w, h) -> rmsd before after ~x ~y ~w ~h)
  |> List.sort (fun a b -> Float.compare b a)
  |> fun changes -> List.nth changes (scrolled_quarters - 1)

let still a b = rmsd a b ~x:0 ~y:0 ~w:a.width ~h:a.height <= still_rmsd

(* The player's tile on the screen while the camera follows them: column 7
   of the 15, 16 pixels a tile (112 pixels in), and 72 pixels down, as the
   fork places it. *)
let tile = 16
let player_x = 7 * tile
let player_y = (4 * tile) + (tile / 2)

(* The two tiles ahead of the player that way: from the tile next to theirs
   to the one after it. *)
let tiles_ahead direction =
  let ({ x = dx; y = dy } : Tile_pos.t) =
    Tile_pos.next { x = 0; y = 0 } direction
  in
  let x = player_x + ((if dx < 0 then 2 * dx else dx) * tile)
  and y = player_y + ((if dy < 0 then 2 * dy else dy) * tile) in
  if dx <> 0 then (x, y, 2 * tile, tile) else (x, y, tile, 2 * tile)

let read ~before ~after direction =
  let scrolled = tap_scroll_change before after > wall_tap_moved_rmsd in
  let boulder_moved =
    (not scrolled)
    &&
    let x, y, w, h = tiles_ahead direction in
    rmsd before after ~x ~y ~w ~h > boulder_moved_rmsd
  in
  { scrolled; boulder_moved }
