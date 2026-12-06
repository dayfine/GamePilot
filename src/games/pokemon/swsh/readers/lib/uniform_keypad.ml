(* Measured on Shield console B at 1920x1080 native (2026-12-06): the OK key
   spans about x=1400..1550, y=680..960, with "OK" in its middle. The strip
   below the text reads (99, 100, 99) on an empty keypad, (0, 255, 208) once a
   digit is typed, and (252, 250, 248) or busier on the dialogs around it. *)

let ok_id = "swsh.uniform_keypad_ok"
let ok_box : Switch.Native_box.t = { x = 1420; y = 880; w = 110; h = 40 }
let probes ~picture = Switch.Box_color.probe ~picture ~id:ok_id ok_box
let max_red = 80.
let min_green = 200.
let min_blue = 160.
let max_spread = 30.

let ok_lit m =
  match Switch.Solid_color.stats m ok_id with
  | Some s ->
      Switch.Solid_color.sum s.stddev <= max_spread
      && s.mean.r <= max_red && s.mean.g >= min_green && s.mean.b >= min_blue
  | None -> false
