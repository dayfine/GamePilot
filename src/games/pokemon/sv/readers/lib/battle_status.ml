let probe_id = "sv.battle_status_badge"

(* x 72 to 80, y 334 to 342 of a 640x360 frame: right of the word, inside the
   badge's rounded end. *)
let badge_box =
  Switch.Native_box.of_fractions
    { left = 0.1125; top = 0.9278; width = 0.0125; height = 0.0222 }

let min_magenta_score = 35.
let min_blue_over_green = 55.
let probes ~picture = Switch.Box_color.probe ~picture ~id:probe_id badge_box
let magenta_score (c : Wire.rgb) = ((c.r +. c.b) /. 2.) -. c.g
let blue_over_green (c : Wire.rgb) = c.b -. c.g

let poisoned m =
  match Switch.Box_color.read m probe_id with
  | None -> false
  | Some stats ->
      magenta_score stats.mean >= min_magenta_score
      && blue_over_green stats.mean >= min_blue_over_green
