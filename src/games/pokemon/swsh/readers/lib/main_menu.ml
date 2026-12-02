(* Solid red band across the top of the X menu, above all icon rows and NEW
   badges: measured on Shield console B (2026-12-02) at (255, 46, 60), sd 0. *)
let top_band : Switch.Native_box.t = { x = 500; y = 20; w = 900; h = 50 }
let top_band_id = "swsh.main_menu_red"
let min_red = 200.
let max_green = 90.
let max_blue = 90.
let max_spread = 20.
let probes ~picture = Switch.Box_color.probe ~picture ~id:top_band_id top_band

let is_menu_red (s : Switch.Solid_color.stats) =
  s.mean.r >= min_red && s.mean.g <= max_green && s.mean.b <= max_blue
  && Switch.Solid_color.sum s.stddev <= max_spread

let shown m =
  match Switch.Solid_color.stats m top_band_id with
  | Some s -> is_menu_red s
  | None -> false
