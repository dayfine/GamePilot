let schoolyard_template =
  "src/games/pokemon/sv/assets/templates/academy_place_schoolyard.png"

let principal_office_template =
  "src/games/pokemon/sv/assets/templates/academy_place_principal_office.png"

let orange_id = "sv.academy_place_list.orange"
let sky_id = "sv.academy_place_list.sky"
let panel_id = "sv.academy_place_list.panel"
let description_id = "sv.academy_place_list.description"

(* The list is told by three solid colours and a place by a
   [core.template_ncc@1] search of the panel's description, which follows the
   highlight. The orange panel right of the scrollbar (about (250, 105, 62)), the
   picture's sky right of the Academy (about (197, 217, 239)), the dark panel
   above its text (about (34, 58, 66)) and the panel's two lines of text. *)
let orange_box : Switch.Native_box.t = { x = 930; y = 400; w = 20; h = 300 }
let sky_box : Switch.Native_box.t = { x = 1760; y = 400; w = 100; h = 40 }
let panel_box : Switch.Native_box.t = { x = 1400; y = 845; w = 400; h = 25 }

let description_area : Switch.Native_box.t =
  { x = 990; y = 850; w = 520; h = 130 }

let description_probe ~picture description =
  Option.map
    (fun box ->
      Wire.template_ncc_probe ~id:description_id ~box ~delivery:Every
        ~template:description ())
    (Switch.Native_box.probe_box ~picture description_area)

let probes ~picture ~description =
  Option.to_list (description_probe ~picture description)
  @ List.concat_map
      (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
      [ (orange_id, orange_box); (sky_id, sky_box); (panel_id, panel_box) ]

(* The list's frames, colours shifted included, sit 9 or more inside every
   bound below (the tests print each colour's range). *)
let max_spread = 40.
let spread (s : Switch.Solid_color.stats) = Switch.Solid_color.sum s.stddev
let flat s = spread s <= max_spread

type range = { lo : float; hi : float }

(* A colour's bounds: each channel's range and the least blue over red. *)
type bounds = { r : range; g : range; b : range; blue_over_red : float }

let orange_bounds =
  {
    r = { lo = 200.; hi = 255. };
    g = { lo = 60.; hi = 150. };
    b = { lo = 0.; hi = 110. };
    blue_over_red = -255.;
  }

let sky_bounds =
  {
    r = { lo = 150.; hi = 235. };
    g = { lo = 0.; hi = 255. };
    b = { lo = 200.; hi = 255. };
    blue_over_red = 20.;
  }

let panel_bounds =
  {
    r = { lo = 0.; hi = 80. };
    g = { lo = 0.; hi = 100. };
    b = { lo = 0.; hi = 110. };
    blue_over_red = 10.;
  }

let between range v = v >= range.lo && v <= range.hi

let within bounds (s : Switch.Solid_color.stats) =
  flat s && between bounds.r s.mean.r && between bounds.g s.mean.g
  && between bounds.b s.mean.b
  && s.mean.b -. s.mean.r >= bounds.blue_over_red

let holds m id test = Switch.Solid_color.holds m id test

let shown m =
  holds m orange_id (within orange_bounds)
  && holds m sky_id (within sky_bounds)
  && holds m panel_id (within panel_bounds)

(* 操場 correlates 0.76 at least (a 640-wide frame; 1.0 at 1080p), the other
   places' descriptions 0.49 at most, colours shifted included. *)
let min_description_score = 0.6

let described m =
  shown m
  &&
  match Effects.probe m description_id with
  | Some (Wire.Template_ncc { score; _ }) -> score >= min_description_score
  | _ -> false
