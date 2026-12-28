(* Made-up sticks, and walks that have sent them. *)
module Estimate = Sv_place.Walk_estimate

(* A loop slower than the console's. *)
let slow =
  { Sv_motion.Loop_delays.on_console with picture_lag_ms = 900.; swap_ms = 700 }

let ahead ?(camera = (0., 0.)) hold_ms : Sv_rules.Walk_args.stick_move =
  { x = 0.; y = 1.; right_stick = camera; hold_ms; jump = false; dash = false }

(* A player who stands at the origin and faces up the plane. *)
let standing =
  Estimate.start Sv_motion.Loop_delays.on_console Sv_motion.Motion.on_foot
    ~tilt:Estimate.lowered_tilt
    { x = 0.; y = 0.; heading = 0. }

let sent ?(from_ms = 1_000.) moves estimate =
  Estimate.sent estimate { asked_ms = from_ms; from_ms; moves }
