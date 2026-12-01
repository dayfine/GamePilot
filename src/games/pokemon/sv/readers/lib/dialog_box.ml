type t = No_dialog | Printing | Finished

let band : Switch.Native_box.t = { x = 540; y = 948; w = 800; h = 15 }
let arrow : Switch.Native_box.t = { x = 1382; y = 920; w = 34; h = 32 }
let band_id = "sv.dialog_band"
let arrow_id = "sv.dialog_arrow"

let white : Wire.color_range =
  let lo = 200 and hi = 255 in
  { min = (lo, lo, lo); max = (hi, hi, hi) }

let arrow_probe ~picture =
  Option.map
    (fun box ->
      Wire.color_count_probe ~id:arrow_id ~box ~delivery:Every ~min:white.min
        ~max:white.max)
    (Switch.Native_box.probe_box ~picture arrow)

let probes ~picture =
  Switch.Box_color.probe ~picture ~id:band_id band
  @ Option.to_list (arrow_probe ~picture)

type teal_range = {
  red_max : float;
  green_lo : float;
  green_hi : float;
  blue_lo : float;
  blue_hi : float;
  max_spread : float;
}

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

let arrow_shows m =
  match Effects.probe m arrow_id with
  | Some (Wire.Color_count { fraction; _ }) -> fraction >= min_arrow_fraction
  | _ -> false

let read m =
  match Switch.Solid_color.stats m band_id with
  | Some s when teal s -> if arrow_shows m then Finished else Printing
  | _ -> No_dialog
