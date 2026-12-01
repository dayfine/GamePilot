type t = Not_shown | Tutorial | Rotating | Fixed

let exit_template = "src/games/pokemon/sv/assets/map/exit.png"

let rotate_template ~language =
  "src/games/pokemon/sv/assets/map/" ^ language ^ "/rotate-hint.png"

let exit_area : Switch.Native_box.t = { x = 1500; y = 110; w = 200; h = 100 }
let rotate_area : Switch.Native_box.t = { x = 1150; y = 880; w = 350; h = 80 }
let footer : Switch.Native_box.t = { x = 1190; y = 885; w = 290; h = 50 }
let exit_id = "sv.map_exit"
let rotate_id = "sv.map_rotate"
let footer_id = "sv.map_footer"

let orange : Wire.color_range =
  let red_lo = 180 and green_lo = 90 and green_hi = 170 and blue_hi = 90 in
  let full = 255 in
  { min = (red_lo, green_lo, 0); max = (full, green_hi, blue_hi) }

let dark : Wire.color_range =
  let hi = 100 in
  { min = (0, 0, 0); max = (hi, hi, hi) }

let search ~picture id area ink template =
  Option.map
    (fun box ->
      Wire.template_match_probe ~ink ~id ~box ~delivery:Every ~template ())
    (Switch.Native_box.probe_box ~picture area)

let probes ~picture ~exit ~rotate =
  List.filter_map Fun.id
    [
      search ~picture exit_id exit_area orange exit;
      search ~picture rotate_id rotate_area dark rotate;
    ]
  @ Switch.Box_color.probe ~picture ~id:footer_id footer

type cream_range = {
  red_min : float;
  green_min : float;
  blue_lo : float;
  blue_hi : float;
  red_over_blue : float;
  max_spread : float;
}

let cream_range =
  {
    red_min = 210.;
    green_min = 200.;
    blue_lo = 150.;
    blue_hi = 235.;
    red_over_blue = 20.;
    max_spread = 30.;
  }

let cream (s : Switch.Solid_color.stats) =
  let c = cream_range in
  s.mean.r >= c.red_min && s.mean.g >= c.green_min && s.mean.b >= c.blue_lo
  && s.mean.b <= c.blue_hi
  && s.mean.r -. s.mean.b >= c.red_over_blue
  && Switch.Solid_color.sum s.stddev <= c.max_spread

let max_score = 0.1

let matched m id =
  match Effects.probe m id with
  | Some (Wire.Template_match { score; _ }) -> score <= max_score
  | _ -> false

let read m =
  if not (matched m exit_id) then Not_shown
  else
    match Switch.Solid_color.stats m footer_id with
    | Some s when cream s -> Tutorial
    | _ -> if matched m rotate_id then Rotating else Fixed
