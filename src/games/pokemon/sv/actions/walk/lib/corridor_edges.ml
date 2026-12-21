module Cs = Sv_readers.Corridor_surface

(* A sector with >= 0.30 floor share is open; below 0.15 or below 70% of the
   most-open sector while another sector is open means a wall, rock or cliff
   drop borders that side. *)
let open_share = 0.30
let blocked_share = 0.15
let relative_wall_ratio = 0.70
let close_ahead_s = 0.9

let sector_of ~best share : Edge_sectors.sector =
  let any_open = best >= open_share in
  if
    any_open
    && (share < blocked_share
       || (share < open_share && share < best *. relative_wall_ratio))
  then { what = Edge_sectors.Wall; ahead = close_ahead_s }
  else { what = Edge_sectors.Open; ahead = Edge_sectors.reach }

let edge_sectors (r : Cs.reading) : Edge_sectors.t =
  let best = Float.max r.left (Float.max r.centre r.right) in
  {
    left = sector_of ~best r.left;
    centre = sector_of ~best r.centre;
    right = sector_of ~best r.right;
  }

let rocks r = Edge_sectors.rocks (edge_sectors r)

let mean_rect (p : Sv_readers.Gray_pgm.t) ~x0 ~x1 ~y0 ~y1 =
  let x0 = max 0 x0 and x1 = min p.width x1 in
  let y0 = max 0 y0 and y1 = min p.height y1 in
  let sum = ref 0 and n = ref 0 in
  for y = y0 to y1 - 1 do
    let row = y * p.width in
    for x = x0 to x1 - 1 do
      sum := !sum + Char.code (String.unsafe_get p.pixels (row + x));
      incr n
    done
  done;
  if !n = 0 then 0. else float_of_int !sum /. float_of_int !n

(* Lower half of 160x40 Far_band (y = 20%..44% of 1080p): horizon, cliff walls,
   rock outcrops and cave walls without the player or minimap. *)
let far_band_luma (p : Sv_readers.Gray_pgm.t) =
  let y0 = p.height * 18 / 40 and y1 = p.height in
  let x_l0 = p.width * 10 / 160 and x_l1 = p.width * 55 / 160 in
  let x_c1 = p.width * 105 / 160 and x_r1 = p.width * 150 / 160 in
  let l = mean_rect p ~x0:x_l0 ~x1:x_l1 ~y0 ~y1 in
  let c = mean_rect p ~x0:x_l1 ~x1:x_c1 ~y0 ~y1 in
  let r = mean_rect p ~x0:x_c1 ~x1:x_r1 ~y0 ~y1 in
  (l, c, r)

let far_band_open_side p =
  let l, _, r = far_band_luma p in
  if r >= l then 1. else -1.

let min_asymmetry = 0.25
let far_wall_ahead_s = 1.0

let far_band_rocks p =
  let l, c, r = far_band_luma p in
  let denom = Float.max (l +. r) 1. in
  let asym = (r -. l) /. denom in
  if (c >= l && c >= r) || Float.abs asym < min_asymmetry then []
  else
    let open_s : Edge_sectors.sector =
      { what = Edge_sectors.Open; ahead = Edge_sectors.reach }
    and wall_s : Edge_sectors.sector =
      { what = Edge_sectors.Wall; ahead = far_wall_ahead_s }
    in
    let e : Edge_sectors.t =
      if asym > 0. then { left = wall_s; centre = open_s; right = open_s }
      else { left = open_s; centre = open_s; right = wall_s }
    in
    Edge_sectors.rocks e

let far_band_mad (a : Sv_readers.Gray_pgm.t) (b : Sv_readers.Gray_pgm.t) =
  let len = min (String.length a.pixels) (String.length b.pixels) in
  if len = 0 then 0.
  else
    let sum = ref 0 in
    for i = 0 to len - 1 do
      let da = Char.code (String.unsafe_get a.pixels i)
      and db = Char.code (String.unsafe_get b.pixels i) in
      sum := !sum + abs (da - db)
    done;
    float_of_int !sum /. float_of_int len
