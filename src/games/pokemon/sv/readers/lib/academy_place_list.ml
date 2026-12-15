let schoolyard_template =
  "src/games/pokemon/sv/assets/templates/academy_place_schoolyard.png"

let principal_office_template =
  "src/games/pokemon/sv/assets/templates/academy_place_principal_office.png"

let schoolyard_template_english =
  "src/games/pokemon/sv/assets/templates/academy_place_schoolyard_en.png"

let principal_office_template_english =
  "src/games/pokemon/sv/assets/templates/academy_place_principal_office_en.png"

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

(* A place's description in another of the game's languages is searched under
   its own id: the first under {!description_id}, the others numbered from 1. *)
let max_descriptions = 4

let description_id_of index =
  if index = 0 then description_id
  else Printf.sprintf "%s.%d" description_id index

let description_probe ~picture index description =
  Option.map
    (fun box ->
      Wire.template_ncc_probe ~id:(description_id_of index) ~box ~delivery:Every
        ~template:description ())
    (Switch.Native_box.probe_box ~picture description_area)

let probes_of ~picture ~descriptions =
  List.concat
    (List.mapi
       (fun index description ->
         Option.to_list (description_probe ~picture index description))
       (List.filteri (fun index _ -> index < max_descriptions) descriptions))
  @ List.concat_map
      (fun (id, box) -> Switch.Box_color.probe ~picture ~id box)
      [ (orange_id, orange_box); (sky_id, sky_box); (panel_id, panel_box) ]

let probes ~picture ~description =
  probes_of ~picture ~descriptions:[ description ]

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

(* Uva Academy's list (Violet) is purple where Naranja's is orange: about (124,
   86, 157). *)
let purple_bounds =
  {
    r = { lo = 85.; hi = 165. };
    g = { lo = 45.; hi = 130. };
    b = { lo = 115.; hi = 205. };
    blue_over_red = 15.;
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
  holds m orange_id (fun s -> within orange_bounds s || within purple_bounds s)
  && holds m sky_id (within sky_bounds)
  && holds m panel_id (within panel_bounds)

(* 操場 correlates 0.76 at least (a 640-wide frame; 1.0 at 1080p), the other
   places' descriptions 0.49 at most, colours shifted included. *)
let min_description_score = 0.6

let description_found m index =
  match Effects.probe m (description_id_of index) with
  | Some (Wire.Template_ncc { score; _ }) -> score >= min_description_score
  | _ -> false

let described m =
  shown m
  && List.exists (description_found m) (List.init max_descriptions Fun.id)
