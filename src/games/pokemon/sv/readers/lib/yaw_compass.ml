type config = {
  focal_px : float;
  picture_width_px : float;
  min_response : float;
  max_step : float;
}

let default_focal_px = Sv_rules.Camera_focal.full_hd_px
let switch_picture_width_px = 1920.0
let default_min_response = 0.5
let default_max_step = 0.08

let default_config =
  {
    focal_px = default_focal_px;
    picture_width_px = switch_picture_width_px;
    min_response = default_min_response;
    max_step = default_max_step;
  }

type step = Turned of float | Warm_up | Weak | Jump
type t = { config : config; yaw_deg : float; counted : int; skipped : int }

let create config = { config; yaw_deg = 0.0; counted = 0; skipped = 0 }
let degrees_in_half_turn = 180.0
let rad_to_deg = degrees_in_half_turn /. Float.pi

let turn_deg config dx =
  -.Float.atan (dx *. config.picture_width_px /. config.focal_px) *. rad_to_deg

let update t (flow : Wire.Motion_flow.t) =
  let c = t.config in
  if not (flow.dt_ms > 0.0) then (t, Warm_up)
  else if not (flow.response >= c.min_response) then
    ({ t with skipped = t.skipped + 1 }, Weak)
  else if not (Float.abs flow.dx <= c.max_step) then
    ({ t with skipped = t.skipped + 1 }, Jump)
  else
    let deg = turn_deg c flow.dx in
    ({ t with yaw_deg = t.yaw_deg +. deg; counted = t.counted + 1 }, Turned deg)

let yaw_deg t = t.yaw_deg

let confidence t =
  let seen = t.counted + t.skipped in
  if seen = 0 then 1.0 else float_of_int t.counted /. float_of_int seen

let skipped t = t.skipped
