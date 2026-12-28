type reading = {
  left_walkable : float;
  center_walkable : float;
  right_walkable : float;
  left_hazard : bool;
  right_hazard : bool;
}

type state = { ema : float; engaged : bool }

type cfg = {
  alpha : float;
  min_floor : float;
  enter_balance : float;
  exit_balance : float;
  gain_deg : float;
  max_deg : float;
  step_deg : float;
}

let cfg =
  {
    alpha = 0.45;
    min_floor = 0.05;
    enter_balance = 0.145;
    exit_balance = 0.115;
    gain_deg = 28.;
    max_deg = 20.;
    step_deg = 2.5;
  }

let initial = { ema = 0.; engaged = false }
let engaged s = s.engaged
let clamp ~limit v = Float.max (-.limit) (Float.min limit v)

let raw_balance (r : reading) =
  let lr = r.left_walkable +. r.right_walkable in
  if lr < cfg.min_floor then 0. else (r.right_walkable -. r.left_walkable) /. lr

let clamp_away_from_hazard (r : reading) deg =
  if deg < 0. && r.left_hazard then 0.
  else if deg > 0. && r.right_hazard then 0.
  else deg

(* The share of ground to run on that makes a part of the view clear. *)
let clear_share = 0.45

let only_a_side_is_clear (r : reading) =
  r.center_walkable < clear_share
  && Float.max r.left_walkable r.right_walkable >= clear_share

let next_engaged st ~ema ~single_hazard =
  if Float.abs ema >= cfg.enter_balance || single_hazard then true
  else if Float.abs ema <= cfg.exit_balance then false
  else st.engaged

let quantized_deg (r : reading) ~ema ~single_hazard =
  let raw_deg = ema *. cfg.gain_deg in
  let q = cfg.step_deg *. Float.round (raw_deg /. cfg.step_deg) in
  let nudged =
    if q = 0. && single_hazard then
      if r.left_hazard && ema >= 0. then cfg.step_deg
      else if r.right_hazard && ema <= 0. then -.cfg.step_deg
      else 0.
    else q
  in
  clamp_away_from_hazard r (clamp ~limit:cfg.max_deg nudged)

let step_active st (r : reading) =
  let ema = (cfg.alpha *. raw_balance r) +. ((1. -. cfg.alpha) *. st.ema) in
  let single_hazard = r.left_hazard <> r.right_hazard in
  let engaged = next_engaged st ~ema ~single_hazard in
  let next = { ema; engaged } in
  let deg = if engaged then quantized_deg r ~ema ~single_hazard else 0. in
  (next, deg)

let step st (r : reading) =
  let best =
    Float.max r.left_walkable (Float.max r.center_walkable r.right_walkable)
  in
  if best < cfg.min_floor then (st, 0.) else step_active st r
