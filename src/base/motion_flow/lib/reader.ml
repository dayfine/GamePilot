let ms_per_second = 1000.0
let half_turn_deg = 180.0
let full_turn_deg = 360.0
let min_vector_norm = 1e-9
let zero = 0.0

type sample = {
  speed_per_s : float;
  heading_deg : float option;
  dx_per_s : float;
  dy_per_s : float;
  div_per_s : float;
  response : float;
  coherence : float;
  dt_ms : float;
}

type invalid_reason = Missing_probe | Warm_up | Low_response
type reading = Valid of sample | Invalid of invalid_reason

let probe (frame : Wire.frame) id =
  match List.assoc_opt id frame.probes with
  | Some (Wire.Motion_flow flow) -> Some flow
  | Some _ | None -> None

let normalize_deg deg =
  let wrapped = Float.rem deg full_turn_deg in
  let positive = if wrapped < zero then wrapped +. full_turn_deg else wrapped in
  if positive >= full_turn_deg || positive = zero then zero else positive

let angular_diff_deg a b =
  let raw = Float.abs (Float.rem (a -. b) full_turn_deg) in
  if raw > half_turn_deg then full_turn_deg -. raw else raw

(* The image moves right ([dx > 0]) and down ([dy > 0]) opposite to the
   player, hence [atan2 (-dx) dy]: 0 = up, 90 = right. *)
let heading_deg_of_flow ~dx ~dy =
  let norm = Float.hypot dx dy in
  if (not (Float.is_finite norm)) || norm < min_vector_norm then None
  else
    let rad = Float.atan2 (-.dx) dy in
    Some (normalize_deg (rad *. half_turn_deg /. Float.pi))

let of_flow ~r_min (flow : Wire.Motion_flow.t) =
  if (not (Float.is_finite flow.dt_ms)) || flow.dt_ms <= zero then
    Invalid Warm_up
  else if (not (Float.is_finite flow.response)) || flow.response < r_min then
    Invalid Low_response
  else
    let scale = ms_per_second /. flow.dt_ms in
    Valid
      {
        speed_per_s = flow.speed *. scale;
        heading_deg = heading_deg_of_flow ~dx:flow.dx ~dy:flow.dy;
        dx_per_s = flow.dx *. scale;
        dy_per_s = flow.dy *. scale;
        div_per_s = flow.div *. scale;
        response = flow.response;
        coherence = flow.coherence;
        dt_ms = flow.dt_ms;
      }

let read ~r_min frame id =
  match probe frame id with
  | None -> Invalid Missing_probe
  | Some flow -> of_flow ~r_min flow
