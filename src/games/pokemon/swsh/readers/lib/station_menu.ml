(* The trains' 3-row destination card (measured on Shield console B at 1920x1080
   native): a white rounded card on the right above the white dialog box.
   - Wedgehurst Station's DLC staff (2026-12-02, station-crown-tundra.jpg):
     "Armor Station" / "Crown Tundra Station" / "Never mind".
   - Crown Tundra Station's ticket gate (2026-12-05,
     station-crown-tundra-gate.jpg): "Wedgehurst Station" / "Wild Area Station"
     / "Quit".
   Row 0 is selected (a black pill whose right end, x=1545..1565, is black past
   either label); row 1's label reaches into x=1410..1535 (text on white); row 2
   is blank white there. *)

let top_id = "swsh.station_card_top"
let bottom_id = "swsh.station_card_bottom"
let row0_pill_id = "swsh.station_row0_pill"
let row1_right_id = "swsh.station_row1_right"
let row2_right_id = "swsh.station_row2_right"
let top_box : Switch.Native_box.t = { x = 1180; y = 622; w = 360; h = 12 }
let bottom_box : Switch.Native_box.t = { x = 1180; y = 824; w = 360; h = 14 }
let row0_pill_box : Switch.Native_box.t = { x = 1545; y = 660; w = 20; h = 20 }

let row1_right_box : Switch.Native_box.t =
  { x = 1410; y = 715; w = 125; h = 38 }

let row2_right_box : Switch.Native_box.t =
  { x = 1410; y = 775; w = 125; h = 38 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:top_id top_box
  @ Switch.Box_color.probe ~picture ~id:bottom_id bottom_box
  @ Switch.Box_color.probe ~picture ~id:row0_pill_id row0_pill_box
  @ Switch.Box_color.probe ~picture ~id:row1_right_id row1_right_box
  @ Switch.Box_color.probe ~picture ~id:row2_right_id row2_right_box

let max_black = 110.
let min_white = 225.
let max_solid_spread = 20.
let min_text_spread = 60.
let min_text_bg = 150.

let is_solid (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_solid_spread

let is_black (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r <= max_black && s.mean.g <= max_black
  && s.mean.b <= max_black

let is_white (s : Switch.Solid_color.stats) =
  is_solid s && s.mean.r >= min_white && s.mean.g >= min_white
  && s.mean.b >= min_white

let has_dark_text_on_white (s : Switch.Solid_color.stats) =
  s.mean.r >= min_text_bg && s.mean.g >= min_text_bg && s.mean.b >= min_text_bg
  && Switch.Solid_color.sum s.stddev >= min_text_spread

let shown m =
  match
    ( Switch.Solid_color.stats m top_id,
      Switch.Solid_color.stats m bottom_id,
      Switch.Solid_color.stats m row0_pill_id,
      Switch.Solid_color.stats m row1_right_id,
      Switch.Solid_color.stats m row2_right_id )
  with
  | Some top, Some bot, Some r0, Some r1, Some r2 ->
      is_white top && is_white bot && is_black r0 && has_dark_text_on_white r1
      && is_white r2
  | _ -> false
