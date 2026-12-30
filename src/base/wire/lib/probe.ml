open Json_fields

type json = Yojson.Safe.t
type box = Probe_box.t = { x : float; y : float; w : float; h : float }

let box_of_json = Probe_box.of_json
let json_of_box = Probe_box.to_json

type delivery = Every | Latest

let delivery_of_string = function
  | "every" -> Ok Every
  | "latest" -> Ok Latest
  | s -> error "probe.delivery: unknown value %S" s

let string_of_delivery = function Every -> "every" | Latest -> "latest"

type color_range = { min : int * int * int; max : int * int * int }

type probe_spec = {
  id : string;
  kind : string;
  box : box;
  delivery : delivery;
  template : string option;
  ink : color_range option;
  skip_seams : bool;
  color_range : color_range option;
  test : Line_shares.test;
  find : Blob_find.params option;
  motion_flow : Motion_flow.params option;
  keyframe : Keyframe_match.params option;
  camera_place : Camera_place.params option;
  upright_quads : Upright_quads.params option;
  ocr : Ocr.params option;
  pixel_shifts : Pixel_shifts.params option;
  scale : float option;
}

let color_stats_kind = "core.color_stats@1"
let template_match_kind = "core.template_match@1"
let template_ncc_kind = "core.template_ncc@1"
let color_count_kind = "core.color_count@1"
let line_shares_kind = "core.line_shares@1"
let find_kind = "core.find@1"
let gray_pixels_kind = "core.gray_pixels@1"
let motion_flow_kind = "core.motion_flow@1"
let keyframe_match_kind = "core.keyframe_match@1"
let camera_place_kind = "core.camera_place@1"
let upright_quads_kind = Upright_quads.kind
let ocr_kind = Ocr.kind
let pixel_shifts_kind = Pixel_shifts.kind

let bare ~id ~kind ~box ~delivery =
  {
    id;
    kind;
    box;
    delivery;
    template = None;
    ink = None;
    skip_seams = false;
    color_range = None;
    test = [];
    find = None;
    motion_flow = None;
    keyframe = None;
    camera_place = None;
    upright_quads = None;
    ocr = None;
    pixel_shifts = None;
    scale = None;
  }

let color_stats_probe ~id ~box ~delivery =
  bare ~id ~kind:color_stats_kind ~box ~delivery

(* [skip_seams]: at a fractional scale (6.5 on the Switch's GBA picture) a
   seam pixel of the scaled mask is a blend a binary box mask only half agrees
   with, a cost of about 1/4 pixel whatever the frame shows. *)
let template_match_probe ?ink ?skip_seams ~id ~box ~delivery ~template () =
  {
    (bare ~id ~kind:template_match_kind ~box ~delivery) with
    template = Some template;
    ink;
    skip_seams = Option.is_some ink && skip_seams = Some true;
  }

(* No [scale] on the wire at 1.0, as before scales were added. *)
let template_ncc_probe ?(scale = 1.) ~id ~box ~delivery ~template () =
  {
    (bare ~id ~kind:template_ncc_kind ~box ~delivery) with
    template = Some template;
    scale = (if scale = 1. then None else Some scale);
  }

let color_count_probe ~id ~box ~delivery ~min ~max =
  {
    (bare ~id ~kind:color_count_kind ~box ~delivery) with
    color_range = Some { min; max };
  }

let line_shares_probe ~id ~box ~delivery ~test =
  if test = [] then Error ("core.line_shares@1 needs a comparison: " ^ id)
  else Ok { (bare ~id ~kind:line_shares_kind ~box ~delivery) with test }

let find_probe ?template ~id ~box ~delivery params =
  {
    (bare ~id ~kind:find_kind ~box ~delivery) with
    template;
    find = Some params;
  }

let gray_pixels_probe ~id ~box ~delivery =
  bare ~id ~kind:gray_pixels_kind ~box ~delivery

let scaled_gray_pixels_probe ~scale ~id ~box ~delivery =
  if Float.is_finite scale && scale > 0. && scale <= 1. then
    Ok
      {
        (bare ~id ~kind:gray_pixels_kind ~box ~delivery) with
        scale = (if scale = 1. then None else Some scale);
      }
  else
    Error (Printf.sprintf "core.gray_pixels@1: scale must be in (0, 1]: %s" id)

let motion_flow_probe ?scale ?grid ?min_dt_ms ?include_cells ~id ~box ~delivery
    () =
  let+ mf = Motion_flow.params ?scale ?grid ?min_dt_ms ?include_cells () in
  {
    (bare ~id ~kind:motion_flow_kind ~box ~delivery) with
    motion_flow = Some mf;
  }

let channels_of_json what j =
  let* l = to_list what j in
  let* l = map_list (to_int what) l in
  match l with
  | [ r; g; b ] -> Ok (r, g, b)
  | _ -> error "%s: expected [r, g, b]" what

let json_of_channels (r, g, b) = `List [ `Int r; `Int g; `Int b ]

(* [what] is the object holding [min] and [max]: the probe, or its ink. *)
let color_range_of_json what j =
  let* min = field_opt what "min" j in
  let* max = field_opt what "max" j in
  match (min, max) with
  | None, None -> Ok None
  | Some min, Some max ->
      let* max = channels_of_json (what ^ ".max") max in
      let+ min = channels_of_json (what ^ ".min") min in
      Some { min; max }
  | _ -> error "%s: min and max come together" what

let color_range_fields { min; max } =
  [ ("min", json_of_channels min); ("max", json_of_channels max) ]

let ink_range ink =
  let* range = color_range_of_json "probe.ink" ink in
  Option.to_result ~none:"probe.ink: needs min and max" range

let ink_of_json j =
  let* ink = field_opt "probe" "ink" j in
  map_option ink_range ink

let json_of_ink p =
  match p.ink with
  | Some range ->
      ("ink", `Assoc (color_range_fields range))
      :: (if p.skip_seams then [ ("skip_seams", `Bool true) ] else [])
  | None -> []

let test_of_json j =
  let* test = field_opt "probe" "test" j in
  Option.fold ~none:(Ok []) ~some:(Line_shares.test_of_json "probe.test") test

let keyframe_match_probe ~id ~box ~delivery params =
  {
    (bare ~id ~kind:keyframe_match_kind ~box ~delivery) with
    keyframe = Some params;
  }

let camera_place_probe ~id ~box ~delivery params =
  {
    (bare ~id ~kind:camera_place_kind ~box ~delivery) with
    camera_place = Some params;
  }

let upright_quads_probe ~id ~box ~delivery params =
  {
    (bare ~id ~kind:upright_quads_kind ~box ~delivery) with
    upright_quads = Some params;
  }

let ocr_probe ~id ~box ~delivery params =
  { (bare ~id ~kind:ocr_kind ~box ~delivery) with ocr = Some params }

let pixel_shifts_probe ~id ~box ~delivery params =
  let kind = pixel_shifts_kind in
  { (bare ~id ~kind ~box ~delivery) with pixel_shifts = Some params }

(* The settings only probes of [settings_kind] have. *)
let if_kind settings_kind params_of_json kind j =
  if kind = settings_kind then Result.map Option.some (params_of_json "probe" j)
  else Ok None

let find_of_json = if_kind find_kind Blob_find.params_of_json
let motion_flow_of_json = if_kind motion_flow_kind Motion_flow.params_of_json
let keyframe_of_json = if_kind keyframe_match_kind Keyframe_match.params_of_json
let camera_place_of_json = if_kind camera_place_kind Camera_place.params_of_json
let quads_of_json = if_kind upright_quads_kind Upright_quads.params_of_json
let ocr_of_json = if_kind ocr_kind Ocr.params_of_json
let pixel_shifts_of_json = if_kind pixel_shifts_kind Pixel_shifts.params_of_json

let scale_of_json what kind j =
  if kind = template_ncc_kind || kind = gray_pixels_kind then
    let* scale = optional_field to_float what "scale" j in
    match scale with
    | Some s when not (Float.is_finite s && s > 0.) ->
        error "%s.scale: must be a positive number" what
    | Some s when kind = gray_pixels_kind && s > 1. ->
        error "%s.scale: must be at most 1" what
    | _ -> Ok scale
  else Ok None

(* The settings only some kinds have, read in the order of the record
   expression this replaces (its last field first). *)
let kind_settings what kind j =
  let* motion_flow = motion_flow_of_json kind j in
  let* find = find_of_json kind j in
  let* test = test_of_json j in
  let* color_range = color_range_of_json what j in
  let* skip_seams = optional_field to_bool what "skip_seams" j in
  let+ ink = ink_of_json j in
  (motion_flow, find, test, color_range, skip_seams = Some true, ink)

let probe_spec_of_json j =
  let what = "probe" in
  let* kind = string_field what "kind" j in
  let* scale = scale_of_json what kind j in
  let* pixel_shifts = pixel_shifts_of_json kind j in
  let* ocr = ocr_of_json kind j in
  let* upright_quads = quads_of_json kind j in
  let* camera_place = camera_place_of_json kind j in
  let* keyframe = keyframe_of_json kind j in
  let* motion_flow, find, test, color_range, skip_seams, ink =
    kind_settings what kind j
  in
  let* template = optional_field to_string what "template" j in
  let* delivery = string_field what "delivery" j in
  let* delivery = delivery_of_string delivery in
  let* box = field what "box" j in
  let* box = box_of_json box in
  let+ id = string_field what "id" j in
  {
    id;
    kind;
    box;
    delivery;
    template;
    ink;
    skip_seams;
    color_range;
    test;
    find;
    motion_flow;
    keyframe;
    camera_place;
    upright_quads;
    ocr;
    pixel_shifts;
    scale;
  }

let json_of_probe_spec p =
  let opt k f = Option.fold ~none:[] ~some:(fun v -> [ (k, f v) ]) in
  let test =
    if p.test = [] then [] else [ ("test", Line_shares.json_of_test p.test) ]
  in
  let find = Option.fold ~none:[] ~some:Blob_find.params_fields p.find in
  let mf = Option.fold ~none:[] ~some:Motion_flow.params_fields p.motion_flow in
  `Assoc
    ([
       ("id", `String p.id);
       ("kind", `String p.kind);
       ("box", json_of_box p.box);
       ("delivery", `String (string_of_delivery p.delivery));
     ]
    @ opt "template" (fun t -> `String t) p.template
    @ opt "scale" (fun s -> `Float s) p.scale
    @ json_of_ink p
    @ Option.fold ~none:[] ~some:color_range_fields p.color_range
    @ test @ find @ mf
    @ Option.fold ~none:[] ~some:Keyframe_match.params_fields p.keyframe
    @ Option.fold ~none:[] ~some:Camera_place.params_fields p.camera_place
    @ Option.fold ~none:[] ~some:Upright_quads.params_fields p.upright_quads
    @ Option.fold ~none:[] ~some:Ocr.params_fields p.ocr
    @ Option.fold ~none:[] ~some:Pixel_shifts.params_fields p.pixel_shifts)
