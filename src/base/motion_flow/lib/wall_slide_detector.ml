let zero = 0.0
let max_response = 1.0
let half_turn_deg = 180.0

type config = {
  r_min : float;
  v_min : float;
  max_angle_error_deg : float;
  startup_grace_ms : float;
  slide_window_ms : float;
}

type pause_reason = Invalid of Reader.invalid_reason | Slow_or_stationary

type status =
  | Grace
  | Aligned of { sample : Reader.sample; angle_error_deg : float }
  | Drifting of {
      sample : Reader.sample;
      angle_error_deg : float;
      sliding_ms : float;
    }
  | Paused of { reason : pause_reason; sliding_ms : float }
  | Sliding of {
      sample : Reader.sample;
      angle_error_deg : float;
      sliding_ms : float;
    }

type t = {
  config : config;
  expected_heading_deg : float;
  start_t_ms : float option;
  prev_t_ms : float option;
  sliding_ms : float;
}

let valid_non_neg x = Float.is_finite x && x >= zero
let valid_open ~lo ~hi x = Float.is_finite x && x > lo && x < hi
let valid_closed ~lo ~hi x = Float.is_finite x && x >= lo && x <= hi

let config ~r_min ~v_min ~max_angle_error_deg ~startup_grace_ms ~slide_window_ms
    =
  if not (valid_closed ~lo:zero ~hi:max_response r_min) then
    Error "wall_slide_detector: r_min must be in [0, 1]"
  else if not (valid_non_neg v_min) then
    Error "wall_slide_detector: v_min must be finite and >= 0"
  else if not (valid_open ~lo:zero ~hi:half_turn_deg max_angle_error_deg) then
    Error "wall_slide_detector: max_angle_error_deg must be in (0, 180)"
  else if not (valid_non_neg startup_grace_ms) then
    Error "wall_slide_detector: startup_grace_ms must be finite and >= 0"
  else if not (Float.is_finite slide_window_ms && slide_window_ms > zero) then
    Error "wall_slide_detector: slide_window_ms must be finite and > 0"
  else
    Ok { r_min; v_min; max_angle_error_deg; startup_grace_ms; slide_window_ms }

let create config ~expected_heading_deg =
  {
    config;
    expected_heading_deg = Reader.normalize_deg expected_heading_deg;
    start_t_ms = None;
    prev_t_ms = None;
    sliding_ms = zero;
  }

let reset ?expected_heading_deg t =
  let expected_heading_deg =
    match expected_heading_deg with
    | None -> t.expected_heading_deg
    | Some deg -> Reader.normalize_deg deg
  in
  {
    t with
    expected_heading_deg;
    start_t_ms = None;
    prev_t_ms = None;
    sliding_ms = zero;
  }

let expected_heading_deg t = t.expected_heading_deg
let sliding_ms t = t.sliding_ms
let is_sliding = function Sliding _ -> true | _ -> false

let elapsed_after_grace ~start_t ~prev_t ~grace_ms ~t_ms =
  let grace_end = start_t +. grace_ms in
  let effective_prev = Float.max prev_t grace_end in
  Float.max zero (t_ms -. effective_prev)

let record_drift t ~dt_ms ~angle_error_deg sample =
  let sliding_ms = t.sliding_ms +. dt_ms in
  let next = { t with sliding_ms } in
  if sliding_ms >= t.config.slide_window_ms then
    (next, Sliding { sample; angle_error_deg; sliding_ms })
  else (next, Drifting { sample; angle_error_deg; sliding_ms })

let eval_heading t ~dt_ms sample heading_deg =
  let angle_error_deg =
    Reader.angular_diff_deg heading_deg t.expected_heading_deg
  in
  if angle_error_deg <= t.config.max_angle_error_deg then
    ({ t with sliding_ms = zero }, Aligned { sample; angle_error_deg })
  else record_drift t ~dt_ms ~angle_error_deg sample

let eval_sample t ~dt_ms (sample : Reader.sample) =
  match sample.heading_deg with
  | None ->
      (t, Paused { reason = Slow_or_stationary; sliding_ms = t.sliding_ms })
  | Some _ when sample.speed_per_s < t.config.v_min ->
      (t, Paused { reason = Slow_or_stationary; sliding_ms = t.sliding_ms })
  | Some heading_deg -> eval_heading t ~dt_ms sample heading_deg

let eval_reading t ~dt_ms = function
  | Reader.Invalid reason ->
      (t, Paused { reason = Invalid reason; sliding_ms = t.sliding_ms })
  | Reader.Valid sample -> eval_sample t ~dt_ms sample

let step t ~t_ms reading =
  let start_t = Option.value t.start_t_ms ~default:t_ms in
  let prev_t = Option.value t.prev_t_ms ~default:t_ms in
  let base = { t with start_t_ms = Some start_t; prev_t_ms = Some t_ms } in
  if t_ms -. start_t < t.config.startup_grace_ms then (base, Grace)
  else
    let dt_ms =
      elapsed_after_grace ~start_t ~prev_t ~grace_ms:t.config.startup_grace_ms
        ~t_ms
    in
    eval_reading base ~dt_ms reading

let update t ~probe_id (frame : Wire.frame) =
  let reading = Reader.read ~r_min:t.config.r_min frame probe_id in
  step t ~t_ms:frame.t_ms reading
