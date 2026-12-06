(* A read missed after a whole hold (no battle) takes the spot the hold should
   have reached: [speed] x [hold_ms] along [heading], at most [limit] times in
   a row. 02.18's third console run (2026-12-06, Scarlet, night) lost the pin
   40 px west of Cortondo West's Pokémon Center: the Center and fly icons on
   the ring and the town's icons on the stitched reference held the match
   under the reader's bar for two reads, though the minimap showed the spot
   the hold aimed at. *)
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
