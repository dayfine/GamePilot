type t = { until_ms : float; tilt : float }

let usual = 24.
let lowered = 36.
let level = 15.
let start ~tilt ~t_ms = { until_ms = t_ms; tilt }
let after_battle ~t_ms = start ~tilt:level ~t_ms
let tilt t = t.tilt

(* Pushed on for longer, the camera stays at its stop. *)
type stops = { up : float; down : float }

let stops = { up = -10.; down = 43. }
let between_stops tilt = Float.max stops.up (Float.min stops.down tilt)

(* A push slows the lower the camera looks: counted in steps this short. *)
let step_ms = 20.

let rec pushed (move : Sv_rules.Walk_args.stick_move) tilt ~left_ms =
  if left_ms <= 0. then tilt
  else
    let step : Sv_nav.Camera_pushes.span =
      { from_ms = 0.; until_ms = Float.min step_ms left_ms }
    in
    let by = Sv_nav.Camera_pushes.tilted [ move ] step ~tilt in
    pushed move (between_stops (tilt +. by)) ~left_ms:(left_ms -. step_ms)

let by_move tilt (move : Sv_rules.Walk_args.stick_move) =
  if snd move.right_stick = 0. then tilt
  else pushed move tilt ~left_ms:(float_of_int move.hold_ms)

let counted t sent ~to_ms =
  if to_ms <= t.until_ms then t
  else
    let moves = Sent_sticks.between sent ~from_ms:t.until_ms ~to_ms in
    { until_ms = to_ms; tilt = List.fold_left by_move t.tilt moves }

let picture_lag_ms = 180.
let shown_ms at_ms = at_ms -. picture_lag_ms
