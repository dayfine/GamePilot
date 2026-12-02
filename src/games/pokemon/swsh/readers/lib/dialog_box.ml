type t = No_dialog | White_dialog | Black_dialog

(* Measured on Shield console B (2026-12-02): the quiet lower margin of the
   white dialog box at y = 1030..1046 is (253, 253, 253), sd 1.5, completely
   below the second line of text. Dark dialog boxes are dark grey (mean >= 20),
   distinct from pure-black (0..15) iris wipes. *)
let lower_band : Switch.Native_box.t = { x = 500; y = 1030; w = 900; h = 16 }
let band_id = "swsh.dialog_band"
let min_white = 225.
let min_dark = 20.
let max_dark = 75.
let max_spread = 12.
let probes ~picture = Switch.Box_color.probe ~picture ~id:band_id lower_band

let is_dark_grey (s : Switch.Solid_color.stats) =
  s.mean.r >= min_dark && s.mean.r <= max_dark && s.mean.g >= min_dark
  && s.mean.g <= max_dark && s.mean.b >= min_dark && s.mean.b <= max_dark

let read m =
  match Switch.Solid_color.stats m band_id with
  | Some s when Switch.Solid_color.sum s.stddev <= max_spread ->
      if s.mean.r >= min_white && s.mean.g >= min_white && s.mean.b >= min_white
      then White_dialog
      else if is_dark_grey s then Black_dialog
      else No_dialog
  | _ -> No_dialog
