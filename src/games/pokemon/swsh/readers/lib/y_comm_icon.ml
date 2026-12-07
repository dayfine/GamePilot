(* At 1080p the tile spans x 0..90, y 990..1080. Its lower corners either
   side of the glyph's stem are plain white; the stem itself is a saturated
   blue (about 42, 83, 219). A white fade over the icon lifts the stem's red
   above [max_blue_red]; the X menu, the map and Gym floors fail the corners. *)
let left_corner : Switch.Native_box.t = { x = 6; y = 1050; w = 18; h = 21 }
let right_corner : Switch.Native_box.t = { x = 63; y = 1050; w = 18; h = 18 }
let stem : Switch.Native_box.t = { x = 43; y = 1057; w = 5; h = 9 }
let left_id = "swsh.y_comm_left"
let right_id = "swsh.y_comm_right"
let stem_id = "swsh.y_comm_stem"
let min_white = 205.
let max_white_spread = 45.
let min_blue = 140.
let max_blue_red = 130.
let max_blue_green = 175.

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:left_id left_corner
  @ Switch.Box_color.probe ~picture ~id:right_id right_corner
  @ Switch.Box_color.probe ~picture ~id:stem_id stem

let is_white (s : Switch.Solid_color.stats) =
  s.mean.r >= min_white && s.mean.g >= min_white && s.mean.b >= min_white
  && Switch.Solid_color.sum s.stddev <= max_white_spread

let is_blue (s : Switch.Solid_color.stats) =
  s.mean.b >= min_blue && s.mean.r <= max_blue_red && s.mean.g <= max_blue_green

let shown m =
  let read = Switch.Solid_color.stats m in
  match (read left_id, read right_id, read stem_id) with
  | Some l, Some r, Some s -> is_white l && is_white r && is_blue s
  | _ -> false
