open Json_fields

type json = Yojson.Safe.t
type box = { x : float; y : float; w : float; h : float }

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let box_of_json j =
  let f = float_field "box" in
  let* h = f "h" j in
  let* w = f "w" j in
  let* y = f "y" j in
  let+ x = f "x" j in
  { x; y; w; h }

let json_of_box { x; y; w; h } =
  `Assoc [ ("x", `Float x); ("y", `Float y); ("w", `Float w); ("h", `Float h) ]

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
}

let color_stats_kind = "core.color_stats@1"
let template_match_kind = "core.template_match@1"
let template_ncc_kind = "core.template_ncc@1"
let color_count_kind = "core.color_count@1"
let line_shares_kind = "core.line_shares@1"
let find_kind = "core.find@1"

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
  }

let color_stats_probe ~id ~box ~delivery =
  bare ~id ~kind:color_stats_kind ~box ~delivery

let template_match_probe ?ink ?skip_seams ~id ~box ~delivery ~template () =
  {
    (bare ~id ~kind:template_match_kind ~box ~delivery) with
    template = Some template;
    ink;
    skip_seams = Option.is_some ink && skip_seams = Some true;
  }

let template_ncc_probe ~id ~box ~delivery ~template =
  {
    (bare ~id ~kind:template_ncc_kind ~box ~delivery) with
    template = Some template;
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

let json_of_color_range = Option.fold ~none:[] ~some:color_range_fields

let ink_range ink =
  let* range = color_range_of_json "probe.ink" ink in
  match range with
  | Some range -> Ok range
  | None -> error "probe.ink: needs min and max"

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
  match test with
  | Some test -> Line_shares.test_of_json "probe.test" test
  | None -> Ok []

let find_of_json kind j =
  if kind = find_kind then
    let+ params = Blob_find.params_of_json "probe" j in
    Some params
  else Ok None

(* The settings only some kinds have, read in the order of the record
   expression this replaces (its last field first). *)
let kind_settings what kind j =
  let* find = find_of_json kind j in
  let* test = test_of_json j in
  let* color_range = color_range_of_json what j in
  let* skip_seams = optional_field to_bool what "skip_seams" j in
  let+ ink = ink_of_json j in
  (find, test, color_range, skip_seams = Some true, ink)

let probe_spec_of_json j =
  let what = "probe" in
  let* kind = string_field what "kind" j in
  let* find, test, color_range, skip_seams, ink = kind_settings what kind j in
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
  }

let json_of_probe_spec p =
  let opt k f = Option.fold ~none:[] ~some:(fun v -> [ (k, f v) ]) in
  let test =
    if p.test = [] then [] else [ ("test", Line_shares.json_of_test p.test) ]
  in
  let find = Option.fold ~none:[] ~some:Blob_find.params_fields p.find in
  `Assoc
    ([
       ("id", `String p.id);
       ("kind", `String p.kind);
       ("box", json_of_box p.box);
       ("delivery", `String (string_of_delivery p.delivery));
     ]
    @ opt "template" (fun t -> `String t) p.template
    @ json_of_ink p
    @ json_of_color_range p.color_range
    @ test @ find)

type rgb = { r : float; g : float; b : float }

let rgb_of_channels what r g b =
  let* b = to_float what b in
  let* g = to_float what g in
  let+ r = to_float what r in
  { r; g; b }

let rgb_of_json what j =
  let* l = to_list what j in
  match l with
  | [ r; g; b ] -> rgb_of_channels what r g b
  | _ -> error "%s: expected [r, g, b]" what

let json_of_rgb { r; g; b } = `List [ `Float r; `Float g; `Float b ]

type probe_result =
  | Color_stats of { mean : rgb; stddev : rgb }
  | Template_match of { score : float; x : float; y : float }
  | Template_ncc of { score : float; x : float; y : float }
  | Color_count of { fraction : float; mean : rgb option }
  | Line_shares of Line_shares.t
  | Find of { blobs : Blob_find.blob list }
  | Other of json

let color_stats_of_json what j =
  let* stddev = field what "stddev" j in
  let* stddev = rgb_of_json "probe.stddev" stddev in
  let* mean = field what "mean" j in
  let+ mean = rgb_of_json "probe.mean" mean in
  Color_stats { mean; stddev }

(* [y], [x], then [score], as the tuple expression this replaces read them. *)
let template_fields what j =
  let f = float_field what in
  let* y = f "y" j in
  let* x = f "x" j in
  let+ score = f "score" j in
  (score, x, y)

let color_count_mean = function
  | `Null -> Ok None
  | mean ->
      let+ mean = rgb_of_json "probe.mean" mean in
      Some mean

let color_count_of_json what j =
  let* mean = field what "mean" j in
  let* mean = color_count_mean mean in
  let+ fraction = float_field what "fraction" j in
  Color_count { fraction; mean }

let probe_result_of_kind what j = function
  | kind when kind = color_stats_kind -> color_stats_of_json what j
  | kind when kind = template_match_kind ->
      let+ score, x, y = template_fields what j in
      Template_match { score; x; y }
  | kind when kind = template_ncc_kind ->
      let+ score, x, y = template_fields what j in
      Template_ncc { score; x; y }
  | kind when kind = color_count_kind -> color_count_of_json what j
  | kind when kind = line_shares_kind ->
      let+ shares = Line_shares.of_json what j in
      Line_shares shares
  | kind when kind = find_kind ->
      let+ blobs = Blob_find.of_json what j in
      Find { blobs }
  | _ -> Ok (Other j)

let probe_result_of_json j =
  let what = "probe result" in
  let* kind = string_field what "kind" j in
  probe_result_of_kind what j kind

let json_of_color_stats mean stddev =
  let f = [ ("mean", json_of_rgb mean); ("stddev", json_of_rgb stddev) ] in
  `Assoc (("kind", `String color_stats_kind) :: f)

let json_of_template_result kind score x y =
  let coords = [ ("score", `Float score); ("x", `Float x); ("y", `Float y) ] in
  `Assoc (("kind", `String kind) :: coords)

let json_of_color_count fraction mean =
  let m = Option.fold ~none:`Null ~some:json_of_rgb mean in
  `Assoc
    [
      ("kind", `String color_count_kind);
      ("fraction", `Float fraction);
      ("mean", m);
    ]

let json_of_probe_result = function
  | Color_stats { mean; stddev } -> json_of_color_stats mean stddev
  | Template_match { score; x; y } ->
      json_of_template_result template_match_kind score x y
  | Template_ncc { score; x; y } ->
      json_of_template_result template_ncc_kind score x y
  | Color_count { fraction; mean } -> json_of_color_count fraction mean
  | Line_shares shares -> Line_shares.to_json shares
  | Find { blobs } -> Blob_find.to_json blobs
  | Other j -> j

let probes_of_json what j =
  let* kv = fields what j in
  map_list
    (fun (id, v) ->
      let+ result = probe_result_of_json v in
      (id, result))
    kv

let json_of_probes probes =
  `Assoc (List.map (fun (id, r) -> (id, json_of_probe_result r)) probes)

type frame = { seq : int; t_ms : float; probes : (string * probe_result) list }

let frame_of_json j =
  let what = "frame" in
  let* probes = field what "probes" j in
  let* probes = probes_of_json "frame.probes" probes in
  let* t_ms = float_field what "t_ms" j in
  let+ seq = int_field what "seq" j in
  { seq; t_ms; probes }

let json_of_frame ~load { seq; t_ms; probes } =
  `Assoc
    [
      ("seq", `Int seq);
      ("load", `Int load);
      ("t_ms", `Float t_ms);
      ("probes", json_of_probes probes);
    ]

let upload_template_result_of_json j =
  string_field "probe.upload_template.result" "template" j

let json_of_upload_template_result hash = `Assoc [ ("template", `String hash) ]

let subscribe_result_of_json j =
  string_list_field "subscribe.result" "subscribed" j

let json_of_subscribe_result ids =
  `Assoc [ ("subscribed", json_of_strings ids) ]

let unsubscribe_result_of_json j =
  string_list_field "unsubscribe.result" "unsubscribed" j

let json_of_unsubscribe_result ids =
  `Assoc [ ("unsubscribed", json_of_strings ids) ]
