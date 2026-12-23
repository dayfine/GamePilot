type reading = {
  left_walkable : float;
  center_walkable : float;
  right_walkable : float;
  left_hazard : bool;
  right_hazard : bool;
  player_anchor : float;
}

type state = { ema : float; engaged : bool; fall_score : int; tapped_ms : int }

type cfg = {
  alpha : float;
  min_floor : float;
  enter_balance : float;
  exit_balance : float;
  gain_deg : float;
  max_deg : float;
  step_deg : float;
  anchor_missing : float;
  anchor_present : float;
  fall_threshold : int;
  tap_ema : float;
  tap_ms : int;
  max_tapped_ms : int;
  unsafe_dodge_ema : float;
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
    anchor_missing = 0.0005;
    anchor_present = 0.002;
    (* 75 frames at 30 Hz ~= 2.5 s: catches real cliff falls (4-5 s to respawn)
       without false-aborting on brief Rotom-Phone ledge drops (~1 s). *)
    fall_threshold = 75;
    tap_ema = 0.65;
    tap_ms = 90;
    max_tapped_ms = 180;
    unsafe_dodge_ema = 0.55;
  }

let initial = { ema = 0.; engaged = false; fall_score = 0; tapped_ms = 0 }
let engaged s = s.engaged
let fell s = s.fall_score >= cfg.fall_threshold

let camera_tap s : (state * Walk_camera_taps.tap) option =
  let dir = if s.ema > 0. then 1 else -1 in
  let next_tapped = s.tapped_ms + cfg.tap_ms in
  if
    (not s.engaged)
    || Float.abs s.ema < cfg.tap_ema
    || next_tapped > cfg.max_tapped_ms
  then None
  else
    Some
      ( { s with tapped_ms = next_tapped },
        { side = float_of_int dir; up = 0.; ms = cfg.tap_ms } )
let clamp ~limit v = Float.max (-.limit) (Float.min limit v)

let raw_balance (r : reading) =
  let lr = r.left_walkable +. r.right_walkable in
  if lr < cfg.min_floor then 0. else (r.right_walkable -. r.left_walkable) /. lr

let clamp_away_from_hazard (r : reading) deg =
  if deg < 0. && r.left_hazard then 0.
  else if deg > 0. && r.right_hazard then 0.
  else deg

let side_unsafe hazard engaged ema_unsafe = hazard || (engaged && ema_unsafe)

let deflect ~blocked ~other deg =
  if not blocked then deg else if other then 0. else -.deg

(* Use hysteresis-smoothed state so a noisy single frame cannot flip-flop a
   dodge between -30 and +30 deg every 20 ms (testing-30). *)
let safe_dodge_deg st (r : reading) deg =
  let left_unsafe =
    side_unsafe r.left_hazard st.engaged (st.ema >= cfg.unsafe_dodge_ema)
  in
  let right_unsafe =
    side_unsafe r.right_hazard st.engaged (st.ema <= -.cfg.unsafe_dodge_ema)
  in
  if deg < 0. then deflect ~blocked:left_unsafe ~other:right_unsafe deg
  else if deg > 0. then deflect ~blocked:right_unsafe ~other:left_unsafe deg
  else deg

let next_fall_score st (r : reading) =
  if r.player_anchor < cfg.anchor_missing then st.fall_score + 1
  else if r.player_anchor >= cfg.anchor_present then max 0 (st.fall_score - 2)
  else st.fall_score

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

let step_active st (r : reading) ~fall_score =
  let ema = (cfg.alpha *. raw_balance r) +. ((1. -. cfg.alpha) *. st.ema) in
  let single_hazard = r.left_hazard <> r.right_hazard in
  let engaged = next_engaged st ~ema ~single_hazard in
  let next = { st with ema; engaged; fall_score } in
  let deg = if engaged then quantized_deg r ~ema ~single_hazard else 0. in
  (next, deg)

let step st (r : reading) =
  let fall_score = next_fall_score st r in
  let best =
    Float.max r.left_walkable (Float.max r.center_walkable r.right_walkable)
  in
  if best < cfg.min_floor then ({ st with fall_score }, 0.)
  else step_active st r ~fall_score
