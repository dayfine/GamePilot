let header : Switch.Native_box.t = { x = 300; y = 15; w = 700; h = 50 }
let footer : Switch.Native_box.t = { x = 0; y = 1005; w = 1300; h = 60 }
let header_id = "sv.options_header"
let footer_id = "sv.options_footer"
let names_area : Switch.Native_box.t = { x = 80; y = 140; w = 540; h = 800 }
let values_area : Switch.Native_box.t = { x = 660; y = 140; w = 340; h = 800 }
let row_id = "sv.options_row"
let value_id = "sv.options_value"
let assets = "src/games/pokemon/sv/assets/options/"
let row_template ~language name = assets ^ language ^ "/row-" ^ name ^ ".png"

let value_template ~language value =
  assets ^ language ^ "/value-" ^ value ^ ".png"

let ink : Wire.color_range =
  let hi = 100 in
  { min = (0, 0, 0); max = (hi, hi, hi) }

let search ~picture id area template =
  Option.map
    (fun box ->
      Wire.template_match_probe ~ink ~id ~box ~delivery:Every ~template ())
    (Switch.Native_box.probe_box ~picture area)

let screen_probes ~picture =
  Switch.Box_color.probe ~picture ~id:header_id header
  @ Switch.Box_color.probe ~picture ~id:footer_id footer

let target_probes ~picture ~row ~value =
  List.filter_map Fun.id
    [
      search ~picture row_id names_area row;
      Option.bind value (search ~picture value_id values_area);
    ]

type band = {
  red_lo : float;
  red_hi : float;
  green_lo : float;
  green_hi : float;
  blue_lo : float;
  blue_hi : float;
}

(* Violet's purple and Scarlet's orange, each with room around the measured
   means. *)
let purple =
  {
    red_lo = 110.;
    red_hi = 190.;
    green_lo = 0.;
    green_hi = 90.;
    blue_lo = 160.;
    blue_hi = 255.;
  }

let orange =
  {
    red_lo = 190.;
    red_hi = 255.;
    green_lo = 60.;
    green_hi = 140.;
    blue_lo = 0.;
    blue_hi = 50.;
  }

let max_spread = 60.
let within lo hi v = v >= lo && v <= hi

let in_band b (s : Switch.Solid_color.stats) =
  within b.red_lo b.red_hi s.mean.r
  && within b.green_lo b.green_hi s.mean.g
  && within b.blue_lo b.blue_hi s.mean.b

let themed (s : Switch.Solid_color.stats) =
  (in_band purple s || in_band orange s)
  && Switch.Solid_color.sum s.stddev <= max_spread

let shown m =
  match
    (Switch.Solid_color.stats m header_id, Switch.Solid_color.stats m footer_id)
  with
  | Some h, Some f -> themed h && themed f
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
