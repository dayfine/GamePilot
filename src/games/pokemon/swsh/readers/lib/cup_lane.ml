(* The box spans 0.72..0.90 of the width and 0.30..0.65 of the height. Its
   mean is about (75, 5, 100) in the right lane, where the purple stadium wall
   beyond the arena fills it: red less green is about 0.7 of blue. Anywhere
   else in the course (blue floor, walls, green arrows) red and green are
   close, under 0.2 of blue. A difference over blue holds when a capture card
   shifts one channel or the brightness. *)
let box : Switch.Native_box.t = { x = 1382; y = 324; w = 346; h = 378 }
let id = "swsh.cup_lane_side"
let min_blue = 60.
let min_red_over_green = 0.41
let probes ~picture = Switch.Box_color.probe ~picture ~id box

let red_over_green (s : Switch.Solid_color.stats) =
  (s.mean.r -. s.mean.g) /. s.mean.b

let in_right_lane m =
  match Switch.Solid_color.stats m id with
  | Some s -> s.mean.b >= min_blue && red_over_green s >= min_red_over_green
  | None -> false
