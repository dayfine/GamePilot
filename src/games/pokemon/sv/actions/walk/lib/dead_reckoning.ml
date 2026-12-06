(* A read missed after a whole hold (no battle) takes the spot the hold should
   have reached: [speed] x [hold_ms] along [heading], at most [limit] times in
   a row: map icons can hold the match under the reader's bar while the player
   stands where the hold aimed. *)
let limit = 2
let ms_per_s = 1000.0
let half_turn_deg = 180.0
let degrees_to_radians = Float.pi /. half_turn_deg

let hold_px (physics : Stick_walk.Move_physics.t) ~hold_ms =
  physics.speed *. float_of_int hold_ms /. ms_per_s

let reckon physics (from : Stick_walk.Map_leg.point) ~heading ~hold_ms :
    Stick_walk.Map_leg.point =
  let d = hold_px physics ~hold_ms in
  let h = heading *. degrees_to_radians in
  { x = from.x +. (d *. Float.sin h); y = from.y -. (d *. Float.cos h) }
