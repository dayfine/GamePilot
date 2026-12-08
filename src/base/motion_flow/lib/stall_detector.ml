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

type t = { config : config; clock : Grace_clock.t; stalled_ms : float }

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
  {
    config;
    clock = Grace_clock.create ~grace_ms:config.startup_grace_ms;
    stalled_ms = zero;
  }

let reset t = { t with clock = Grace_clock.reset t.clock; stalled_ms = zero }
let stalled_ms t = t.stalled_ms
let is_stalled = function Stalled _ -> true | _ -> false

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

let step t ~t_ms reading =
  let clock, tick = Grace_clock.step t.clock ~t_ms in
  let base = { t with clock } in
  match tick with
  | Grace_clock.Grace -> (base, Grace)
  | Grace_clock.Elapsed dt_ms -> eval_reading base ~dt_ms reading

let update t ~probe_id (frame : Wire.frame) =
  let reading = Reader.read ~r_min:t.config.r_min frame probe_id in
  step t ~t_ms:frame.t_ms reading
