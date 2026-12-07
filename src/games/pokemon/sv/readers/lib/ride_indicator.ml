type t = On_foot | Riding

(* x 96 to 576, y 1075 to 1078 at 1080p. *)
let strip =
  Switch.Native_box.of_fractions
    { left = 0.05; top = 0.995; width = 0.25; height = 0.003 }

let strip_id = "sv.ride_indicator"
let probes ~picture = Switch.Box_color.probe ~picture ~id:strip_id strip

(* On foot the strip reads about (20, 40, 45), riding (255, 255, 176); either
   with little spread. A dark overworld would read on foot: read it only with
   the menu open. *)
type dark = { max_sum : float }
type yellow = { min_red_green : float; min_red_over_blue : float }

let dark = { max_sum = 250. }
let yellow = { min_red_green = 200.; min_red_over_blue = 40. }
let max_stddev_sum = 30.

let is_dark (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.mean <= dark.max_sum

let is_yellow (s : Switch.Solid_color.stats) =
  s.mean.r >= yellow.min_red_green
  && s.mean.g >= yellow.min_red_green
  && s.mean.r -. s.mean.b >= yellow.min_red_over_blue

let of_stats (s : Switch.Solid_color.stats) =
  if Switch.Solid_color.sum s.stddev > max_stddev_sum then None
  else if is_dark s then Some On_foot
  else if is_yellow s then Some Riding
  else None

let read m = Option.bind (Switch.Solid_color.stats m strip_id) of_stats
