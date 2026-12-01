let header : Frame_pixels.t = { x = 300; y = 15; w = 700; h = 50 }
let footer : Frame_pixels.t = { x = 0; y = 1005; w = 1300; h = 60 }
let header_id = "sv.options_header"
let footer_id = "sv.options_footer"
let names_area : Frame_pixels.t = { x = 80; y = 140; w = 540; h = 800 }
let values_area : Frame_pixels.t = { x = 660; y = 140; w = 340; h = 800 }
let row_id = "sv.options_row"
let value_id = "sv.options_value"
let assets = "src/games/pokemon/sv/assets/options/"
let row_template name = assets ^ "row-" ^ name ^ ".png"
let value_template value = assets ^ "value-" ^ value ^ ".png"

let ink : Wire.color_range =
  let hi = 100 in
  { min = (0, 0, 0); max = (hi, hi, hi) }

let search ~picture id area template =
  Option.map
    (fun box ->
      Wire.template_match_probe ~ink ~id ~box ~delivery:Every ~template ())
    (Frame_pixels.probe_box ~picture area)

let screen_probes ~picture =
  List.filter_map Fun.id
    [
      Frame_pixels.stats_probe ~picture header_id header;
      Frame_pixels.stats_probe ~picture footer_id footer;
    ]

let target_probes ~picture ~row ~value =
  List.filter_map Fun.id
    [
      search ~picture row_id names_area row;
      Option.bind value (search ~picture value_id values_area);
    ]

type purple_range = {
  red_lo : float;
  red_hi : float;
  green_max : float;
  blue_min : float;
  max_spread : float;
}

let purple_range =
  {
    red_lo = 110.;
    red_hi = 190.;
    green_max = 90.;
    blue_min = 160.;
    max_spread = 60.;
  }

let purple (s : Switch.Solid_color.stats) =
  let p = purple_range in
  s.mean.r >= p.red_lo && s.mean.r <= p.red_hi && s.mean.g <= p.green_max
  && s.mean.b >= p.blue_min
  && Switch.Solid_color.sum s.stddev <= p.max_spread

let shown m =
  match
    (Switch.Solid_color.stats m header_id, Switch.Solid_color.stats m footer_id)
  with
  | Some h, Some f -> purple h && purple f
  | _ -> false

let max_score = 0.04
let frame_height = 1080.
let max_row_gap = 20.

let found m id =
  match Effects.probe m id with
  | Some (Wire.Template_match { score; y; _ }) when score <= max_score ->
      Some (y *. frame_height)
  | _ -> None

let on_row m = shown m && Option.is_some (found m row_id)

let value_set m =
  match (found m row_id, found m value_id) with
  | Some r, Some v -> shown m && Float.abs (r -. v) <= max_row_gap
  | _ -> false
