type t = On_foot | Riding

(* x 96 to 576, y 1075 to 1078 at 1080p. *)
let strip =
  Switch.Native_box.of_fractions
    { left = 0.05; top = 0.995; width = 0.25; height = 0.003 }

let strip_id = "sv.ride_indicator"
let probes ~picture = Switch.Box_color.probe ~picture ~id:strip_id strip

(* On foot the strip is a flat (20, 40, 45): its sum is 105 to 112 on console
   frames, 139 at most with the colours shifted, its stddevs 10 at most. The
   sum limit is the middle between that 139 and a map app menu's 157. Riding it
   is (255, 255, 176). Grass in deep shade (139 and 142) and a black screen
   still read on foot: read it only with the menu open. *)
type dark = { max_sum : float; max_dark_spread : float }

type yellow = {
  min_red_green : float;
  min_red_over_blue : float;
  max_yellow_spread : float;
}

let dark = { max_sum = 148.; max_dark_spread = 15. }

let yellow =
  { min_red_green = 200.; min_red_over_blue = 40.; max_yellow_spread = 30. }

let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev

let is_dark (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.mean <= dark.max_sum
  && spread s <= dark.max_dark_spread

let is_yellow (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow.min_red_green
  && s.mean.g >= yellow.min_red_green
  && s.mean.r -. s.mean.b >= yellow.min_red_over_blue
  && spread s <= yellow.max_yellow_spread

let of_stats (s : Switch.Solid_color.stats) =
  if is_dark s then Some On_foot else if is_yellow s then Some Riding else None

let read m = Option.bind (Switch.Solid_color.stats m strip_id) of_stats
