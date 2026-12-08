(* Solid red band across the top of the X menu at 1080p, above all icon rows
   and NEW badges: near (255, 46, 60), sd 0. Motostoke Stadium's dome, seen
   from the gym mission's field, is a solid red too but near (200, 2, 1): the
   menu's green and blue floors tell the two apart. *)
let top_band : Switch.Native_box.t = { x = 500; y = 20; w = 900; h = 50 }
let top_band_id = "swsh.main_menu_red"
let min_red = 200.
let min_green = 20.
let max_green = 90.
let min_blue = 25.
let max_blue = 90.
let max_spread = 20.
let probes ~picture = Switch.Box_color.probe ~picture ~id:top_band_id top_band

let is_menu_red (s : Switch.Solid_color.stats) =
  s.mean.r >= min_red && s.mean.g >= min_green && s.mean.g <= max_green
  && s.mean.b >= min_blue && s.mean.b <= max_blue
  && Switch.Solid_color.sum s.stddev <= max_spread

let shown m =
  match Switch.Solid_color.stats m top_band_id with
  | Some s -> is_menu_red s
  | None -> false
