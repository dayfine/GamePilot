let zero = 0.0
let max_response = 1.0

type config = {
  r_min : float;
  v_min : float;
  startup_grace_ms : float;
  stall_window_ms : float;
}

type status =
  | Grace
  | Moving of Reader.sample
  | Slow of { sample : Reader.sample; stalled_ms : float }
  | Paused of { reason : Reader.invalid_reason; stalled_ms : float }
  | Stalled of { sample : Reader.sample; stalled_ms : float }

type t = {
  config : config;
  start_t_ms : float option;
  prev_t_ms : float option;
  stalled_ms : float;
}

let valid_non_neg x = Float.is_finite x && x >= zero

let config ~r_min ~v_min ~startup_grace_ms ~stall_window_ms =
  if not (Float.is_finite r_min && r_min >= zero && r_min <= max_response) then
    Error "stall_detector: r_min must be in [0, 1]"
  else if not (valid_non_neg v_min) then
    Error "stall_detector: v_min must be finite and >= 0"
  else if not (valid_non_neg startup_grace_ms) then
    Error "stall_detector: startup_grace_ms must be finite and >= 0"
  else if not (Float.is_finite stall_window_ms && stall_window_ms > zero) then
    Error "stall_detector: stall_window_ms must be finite and > 0"
  else Ok { r_min; v_min; startup_grace_ms; stall_window_ms }

let create config =
  { config; start_t_ms = None; prev_t_ms = None; stalled_ms = zero }

let reset t = { t with start_t_ms = None; prev_t_ms = None; stalled_ms = zero }
let stalled_ms t = t.stalled_ms
let is_stalled = function Stalled _ -> true | _ -> false

(* Clamps the interval start to the end of the grace period so time spent in
   grace never leaks into the stall window on the first post-grace frame. *)
let elapsed_after_grace ~start_t ~prev_t ~grace_ms ~t_ms =
  let grace_end = start_t +. grace_ms in
  let effective_prev = Float.max prev_t grace_end in
  Float.max zero (t_ms -. effective_prev)

let eval_reading t ~dt_ms = function
  | Reader.Invalid reason -> (t, Paused { reason; stalled_ms = t.stalled_ms })
  | Reader.Valid sample when sample.speed_per_s >= t.config.v_min ->
      ({ t with stalled_ms = zero }, Moving sample)
  | Reader.Valid sample ->
      let stalled_ms = t.stalled_ms +. dt_ms in
      let next = { t with stalled_ms } in
      if stalled_ms >= t.config.stall_window_ms then
        (next, Stalled { sample; stalled_ms })
      else (next, Slow { sample; stalled_ms })

(* Time is the frame clock, not the sum of [reading.dt_ms]: it also counts
   frames skipped by [min_dt_ms] and frozen frames the client deduplicated. *)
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
