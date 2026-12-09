(* The box spans 0.72..0.90 of the width and 0.30..0.65 of the height. In the
   right lane the purple stadium wall beyond the arena fills it: its purple
   tint, red less green over blue, is at least 0.432 on every lane frame and at
   most 0.38 on the bright blue floor elsewhere. Darker not-lane views (the exit
   platform, the course start) reach 0.59 once a capture card shifts a channel,
   but their blue stays at most 58.5, against at least 67.2 in the lane: the
   blue limit sits between. A difference over blue survives a capture card
   shifting one channel or the brightness. *)
let box : Switch.Native_box.t = { x = 1382; y = 324; w = 346; h = 378 }
let id = "swsh.cup_lane_side"
let min_blue = 63.
let min_purple_tint = 0.41
let probes ~picture = Switch.Box_color.probe ~picture ~id box

(* Red less green, over blue: high on the dark purple outside the arena. *)
let purple_tint (s : Switch.Solid_color.stats) =
  (s.mean.r -. s.mean.g) /. s.mean.b

let in_right_lane m =
  match Switch.Solid_color.stats m id with
  | Some s -> s.mean.b >= min_blue && purple_tint s >= min_purple_tint
  | None -> false
