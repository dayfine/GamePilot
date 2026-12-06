(* Measured on Shield console B at 1920x1080 native (2026-12-06; frames in
   test/images/menus):
   - the OK key spans about x=1400..1550, y=680..960, "OK" in its middle; the
     strip below the text reads (99, 101, 98) on an empty keypad and (0, 255,
     207) once a digit is typed;
   - the keys' strip at x=900..1020, y=600..640 (key "2" and its label) reads
     (96, 96, 94) on the keypad.
   The save screens' teal, (39, 205, 203) over the same OK strip, is what the
   neutral grey keys rule out: its key strip reads the same teal.
   Headroom on the lit frame: red 0 vs at most 60, green 255 vs at least 200,
   blue 207 vs at least 160, OK spread 0 vs at most 30; keys' channels 2 apart
   vs at most 20, their mean 95 vs 60..140. *)

let ok_id = "swsh.uniform_keypad_ok"
let keys_id = "swsh.uniform_keypad_keys"
let ok_box : Switch.Native_box.t = { x = 1420; y = 880; w = 110; h = 40 }
let keys_box : Switch.Native_box.t = { x = 900; y = 600; w = 120; h = 40 }

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:ok_id ok_box
  @ Switch.Box_color.probe ~picture ~id:keys_id keys_box

let max_red = 60.
let min_green = 200.
let min_blue = 160.
let max_spread = 30.
let max_channel_gap = 20.
let min_grey = 60.
let max_grey = 140.
let channels = 3.

let is_teal (s : Switch.Solid_color.stats) =
  Switch.Solid_color.sum s.stddev <= max_spread
  && s.mean.r <= max_red && s.mean.g >= min_green && s.mean.b >= min_blue

let is_neutral_grey (s : Switch.Solid_color.stats) =
  let { Wire.r; g; b } = s.mean in
  let mean = Switch.Solid_color.sum s.mean /. channels in
  Float.abs (r -. g) <= max_channel_gap
  && Float.abs (g -. b) <= max_channel_gap
  && mean >= min_grey && mean <= max_grey

let ok_lit m =
  match
    (Switch.Solid_color.stats m ok_id, Switch.Solid_color.stats m keys_id)
  with
  | Some ok, Some keys -> is_teal ok && is_neutral_grey keys
  | _ -> false
