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
