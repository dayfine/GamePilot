let probe_id = "sv.battle_hp_left"

let left_tip_box =
  Switch.Native_box.of_fractions
    { left = 0.052; top = 0.880; width = 0.016; height = 0.020 }

let green_g_min = 140.
let green_g_over_r_min = 60.
let probes ~picture = Switch.Box_color.probe ~picture ~id:probe_id left_tip_box

let is_green (c : Wire.rgb) =
  c.g -. c.r >= green_g_over_r_min && c.g >= green_g_min

let is_low (frame : Wire.frame) =
  match Switch.Box_color.read frame probe_id with
  | None -> false
  | Some stats -> not (is_green stats.mean)
