type t = No_dialog | Printing | Finished

(* Below a second line's descenders. It reads (20, 40, 45) or about
   (241, 241, 241) with no spread. Once the text has printed, the teal box's
   arrow is 16 to 18% white and the grey box's 12% navy; before, none. *)
let band : Switch.Native_box.t = { x = 540; y = 948; w = 800; h = 15 }
let top_border : Switch.Native_box.t = { x = 461; y = 767; w = 998; h = 43 }
let bottom_border : Switch.Native_box.t = { x = 461; y = 950; w = 998; h = 43 }
let arrow : Switch.Native_box.t = { x = 1382; y = 920; w = 34; h = 32 }
let navy_arrow : Switch.Native_box.t = { x = 1384; y = 920; w = 32; h = 42 }
let band_id = "sv.dialog_band"
let top_border_id = "sv.dialog_top_border"
let bottom_border_id = "sv.dialog_bottom_border"
let arrow_id = "sv.dialog_arrow"
let navy_arrow_id = "sv.dialog_navy_arrow"

let white : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let navy : Wire.color_range =
  let green_lo = 30 and blue_lo = 70 in
  let red_hi = 90 and green_hi = 140 and blue_hi = 200 in
  { min = (0, green_lo, blue_lo); max = (red_hi, green_hi, blue_hi) }

let count_probe ~picture id area (range : Wire.color_range) =
  Option.map
    (fun box ->
      Wire.color_count_probe ~id ~box ~delivery:Every ~min:range.min
        ~max:range.max)
    (Switch.Native_box.probe_box ~picture area)

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:band_id band
  @ List.filter_map Fun.id
      [
        count_probe ~picture arrow_id arrow white;
        count_probe ~picture navy_arrow_id navy_arrow navy;
      ]

let edge_probes ~picture =
  Switch.Box_color.probe ~picture ~id:top_border_id top_border
  @ Switch.Box_color.probe ~picture ~id:bottom_border_id bottom_border

type teal_range = {
  red_max : float;
  green_lo : float;
  green_hi : float;
  blue_lo : float;
  blue_hi : float;
  max_spread : float;
}

(* The teal box's band: stddevs summing to under 3 on dialogs, 16 on the dark
   blue background behind the main menu. *)
let teal_range =
  {
    red_max = 50.;
    green_lo = 15.;
    green_hi = 70.;
    blue_lo = 20.;
    blue_hi = 75.;
    max_spread = 8.;
  }

let teal (s : Switch.Solid_color.stats) =
  let t = teal_range in
  s.mean.r <= t.red_max && s.mean.g >= t.green_lo && s.mean.g <= t.green_hi
  && s.mean.b >= t.blue_lo && s.mean.b <= t.blue_hi
  && Switch.Solid_color.sum s.stddev <= t.max_spread

let min_arrow_fraction = 0.08
let min_navy_fraction = 0.05

let shows m id least =
  match Switch.Color_share.read m id with
  | Some share -> share >= least
  | None -> false

let state arrow = if arrow then Finished else Printing

(* The grey box's band, about (242, 242, 242) with stddevs summing to 3 at
   most: solid, unlike a white wall or stair in the sun (about (240, 250, 252),
   16 or more). And neutral, its channels within 1 of each other (13 with one
   channel shifted by 12): bright blue-white snow and floors are as solid, but
   their blue tops their red by 36 to 61 (Montenevera's snow, (200, 230, 255)). *)
let max_grey_spread = 8.
let max_grey_channel_spread = 18.

let channel_spread (c : Wire.rgb) =
  Float.max c.r (Float.max c.g c.b) -. Float.min c.r (Float.min c.g c.b)

let grey_band (s : Switch.Solid_color.stats) =
  Menu_colors.light_grey s
  && Switch.Solid_color.sum s.stddev <= max_grey_spread
  && channel_spread s.mean <= max_grey_channel_spread

(* The fork's limits. A strip that holds an edge of the box and what lies past
   it is uneven; one inside a big white thing is as even as the band. *)
let min_top_spread = 50.
let min_bottom_spread = 20.

let is_uneven m id least =
  match Switch.Solid_color.stats m id with
  | Some s -> Switch.Solid_color.sum s.stddev >= least
  | None -> true

let has_edges m =
  is_uneven m top_border_id min_top_spread
  && is_uneven m bottom_border_id min_bottom_spread

let read m =
  match Switch.Solid_color.stats m band_id with
  | Some s when teal s -> state (shows m arrow_id min_arrow_fraction)
  | Some s when grey_band s && has_edges m ->
      state (shows m navy_arrow_id min_navy_fraction)
  | _ -> No_dialog

let grey_box m =
  match Switch.Solid_color.stats m band_id with
  | Some s -> grey_band s && has_edges m
  | None -> false
