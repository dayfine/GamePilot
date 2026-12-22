module Cs = Sv_readers.Corridor_surface

(* A sector with >= 0.30 floor share is open; below 0.15 while another sector is
   open means a wall, rock or cliff drop borders that side. *)
let open_share = 0.30
let blocked_share = 0.15
let close_ahead_s = 0.9

let sector_of ~any_open share : Edge_sectors.sector =
  if any_open && share < blocked_share then
    { what = Edge_sectors.Wall; ahead = close_ahead_s }
  else { what = Edge_sectors.Open; ahead = Edge_sectors.reach }

let edge_sectors (r : Cs.reading) : Edge_sectors.t =
  let any_open =
    r.left >= open_share || r.centre >= open_share || r.right >= open_share
  in
  {
    left = sector_of ~any_open r.left;
    centre = sector_of ~any_open r.centre;
    right = sector_of ~any_open r.right;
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
let fb_grid_w = 160
let fb_grid_h = 40
let fb_y0 = 18
let fb_left_x0 = 10
let fb_left_x1 = 55
let fb_centre_x1 = 105
let fb_right_x1 = 150

let far_band_luma (p : Sv_readers.Gray_pgm.t) =
  let y0 = p.height * fb_y0 / fb_grid_h and y1 = p.height in
  let x_l0 = p.width * fb_left_x0 / fb_grid_w
  and x_l1 = p.width * fb_left_x1 / fb_grid_w in
  let x_c1 = p.width * fb_centre_x1 / fb_grid_w
  and x_r1 = p.width * fb_right_x1 / fb_grid_w in
  let l = mean_rect p ~x0:x_l0 ~x1:x_l1 ~y0 ~y1 in
  let c = mean_rect p ~x0:x_l1 ~x1:x_c1 ~y0 ~y1 in
  let r = mean_rect p ~x0:x_c1 ~x1:x_r1 ~y0 ~y1 in
  (l, c, r)

let far_band_open_side p =
  let l, _, r = far_band_luma p in
  if r >= l then 1. else -1.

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

type centre_state = { ema : float; init : bool; tapped_ms : int }

type centre_cfg = {
  alpha : float;
  min_floor : float;
  max_deg : float;
  panic_deg : float;
  deadband_deg : float;
  step_deg : float;
  tap_ema : float;
  tap_ms : int;
  max_tapped_ms : int;
  max_dodge_deg : float;
}

let centre_cfg =
  {
    alpha = 0.45;
    min_floor = 0.05;
    max_deg = 22.;
    panic_deg = 30.;
    deadband_deg = 3.;
    step_deg = 5.;
    tap_ema = 0.45;
    tap_ms = 50;
    max_tapped_ms = 200;
    max_dodge_deg = 45.;
  }

let empty_centre = { ema = 0.; init = false; tapped_ms = 0 }
let clamp_deg ~limit v = Float.max (-.limit) (Float.min limit v)

let centre_step st (r : Cs.reading) =
  let best = Float.max r.left (Float.max r.centre r.right) in
  if best < centre_cfg.min_floor then (st, 0.)
  else
    let lr = r.left +. r.right in
    let raw =
      if lr < centre_cfg.min_floor then 0. else (r.right -. r.left) /. lr
    in
    let ema =
      if not st.init then raw
      else (centre_cfg.alpha *. raw) +. ((1. -. centre_cfg.alpha) *. st.ema)
    in
    let next = { st with ema; init = true } in
    let gain =
      if r.centre < blocked_share then centre_cfg.panic_deg
      else centre_cfg.max_deg
    in
    let raw_deg = ema *. gain in
    let deg =
      if Float.abs raw_deg < centre_cfg.deadband_deg then 0.
      else
        clamp_deg ~limit:centre_cfg.panic_deg
          (centre_cfg.step_deg *. Float.round (raw_deg /. centre_cfg.step_deg))
    in
    (next, deg)

let apply_camera_tap st dir =
  let next_ms = st.tapped_ms + (dir * centre_cfg.tap_ms) in
  let tap : Walk_camera_taps.tap =
    { side = float_of_int dir; up = 0.; ms = centre_cfg.tap_ms }
  in
  if abs next_ms > centre_cfg.max_tapped_ms then None
  else Some ({ st with tapped_ms = next_ms }, tap)

let centre_camera_tap st : (centre_state * Walk_camera_taps.tap) option =
  if not (st.init && Float.abs st.ema >= centre_cfg.tap_ema) then None
  else apply_camera_tap st (if st.ema > 0. then 1 else -1)

let clamp_away_from_wall (r : Cs.reading) deg =
  let capped = clamp_deg ~limit:centre_cfg.max_dodge_deg deg in
  if capped < 0. && r.left < open_share && r.right >= open_share then 0.
  else if capped > 0. && r.right < open_share && r.left >= open_share then 0.
  else capped
