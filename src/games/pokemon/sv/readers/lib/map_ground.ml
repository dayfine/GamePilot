let window_px = 3
let sea_min_gray = 120.
let sea_max_gray = 150.
let sea_max_spread = 4.

let gray (m : Gray_pgm.t) x y =
  float_of_int (Char.code m.pixels.[(y * m.width) + x])

(* The window's grays, clipped to the map. *)
let window (m : Gray_pgm.t) cx cy =
  let clip lo hi v = max lo (min hi v) in
  let x0 = clip 0 (m.width - 1) (cx - window_px)
  and x1 = clip 0 (m.width - 1) (cx + window_px)
  and y0 = clip 0 (m.height - 1) (cy - window_px)
  and y1 = clip 0 (m.height - 1) (cy + window_px) in
  List.concat_map
    (fun y -> List.init (x1 - x0 + 1) (fun i -> gray m (x0 + i) y))
    (List.init (y1 - y0 + 1) (fun i -> y0 + i))

let mean vs = List.fold_left ( +. ) 0. vs /. float_of_int (List.length vs)

let spread vs =
  let m = mean vs in
  sqrt (mean (List.map (fun v -> (v -. m) *. (v -. m)) vs))

let sea vs =
  let m = mean vs in
  m >= sea_min_gray && m <= sea_max_gray && spread vs <= sea_max_spread

let on_land (m : Gray_pgm.t) ~x ~y =
  let cx = int_of_float (Float.round x) and cy = int_of_float (Float.round y) in
  if cx < 0 || cy < 0 || cx >= m.width || cy >= m.height then None
  else Some (not (sea (window m cx cy)))
