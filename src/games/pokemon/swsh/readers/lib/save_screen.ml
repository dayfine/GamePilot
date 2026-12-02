type t = Not_shown | Prompt | Saving_or_done

(* Measured on Shield console B (2026-12-02): top-right cyan is (39, 205, 203),
   sd 0; the black "Save your progress" pill is (34, 34, 34). *)
let cyan_band : Switch.Native_box.t = { x = 1350; y = 50; w = 450; h = 120 }
let save_pill : Switch.Native_box.t = { x = 1060; y = 770; w = 620; h = 40 }
let cyan_id = "swsh.save_cyan"
let pill_id = "swsh.save_pill"
let max_cyan_red = 85.
let min_cyan_gb = 160.
let max_cyan_spread = 20.
let max_pill_channel = 80.

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:cyan_id cyan_band
  @ Switch.Box_color.probe ~picture ~id:pill_id save_pill

let is_cyan (s : Switch.Solid_color.stats) =
  s.mean.r <= max_cyan_red && s.mean.g >= min_cyan_gb && s.mean.b >= min_cyan_gb
  && Switch.Solid_color.sum s.stddev <= max_cyan_spread

let is_dark_pill (s : Switch.Solid_color.stats) =
  s.mean.r <= max_pill_channel
  && s.mean.g <= max_pill_channel
  && s.mean.b <= max_pill_channel

let read m =
  match Switch.Solid_color.stats m cyan_id with
  | Some s when is_cyan s -> (
      match Switch.Solid_color.stats m pill_id with
      | Some p when is_dark_pill p -> Prompt
      | _ -> Saving_or_done)
  | _ -> Not_shown
