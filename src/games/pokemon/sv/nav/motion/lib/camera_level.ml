let tilt_step : Bounded_step.t = { least = 6.; most = 8. }

let step ~edge_below ~tilted =
  Bounded_step.toward tilt_step (edge_below -. tilted)

(* The end of open ground is at most so far below the horizon. *)
let horizon_within = 7.

(* The picture's top, in degrees above its middle: about 23.2. *)
let top =
  let half_height_px = 540. and half_turn = 180. in
  Float.atan (half_height_px /. Sv_rules.Camera_focal.full_hd_px)
  *. half_turn /. Float.pi

(* Grass that ends so near the picture's top reaches it. *)
let top_within = 0.2

type ground = Level | May_slope

(* Up to level and no further, and not for a small rest of the way there. *)
let up_to_level ~looks_down by =
  if by >= 0. then by
  else if looks_down < tilt_step.least then 0.
  else Float.max by (-.looks_down)

let step_if_horizon ground ~edge_below ~tilt ~tilted =
  let as_the_horizon = tilt +. edge_below <= horizon_within in
  let hidden = ground = Level && edge_below <= top_within -. top in
  if as_the_horizon || hidden then
    up_to_level ~looks_down:(tilt +. tilted) (step ~edge_below ~tilted)
  else 0.

let step_up_to_level ~tilt =
  Float.min 0. (Bounded_step.toward tilt_step (-.tilt))

let step_down_to lowest ~tilt =
  Float.max 0. (Bounded_step.toward tilt_step (lowest -. tilt))
