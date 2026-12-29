let full_hd_px = 1260.
let full_hd_width_px = 1920.
let widths = full_hd_px /. full_hd_width_px
let px ~width_px = widths *. width_px

let degrees_right column =
  let half_turn = 180. in
  Float.atan ((column -. (full_hd_width_px /. 2.)) /. full_hd_px)
  *. half_turn /. Float.pi
