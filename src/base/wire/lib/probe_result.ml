open Json_fields

type json = Yojson.Safe.t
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
  | Gray_pixels of { width : int; height : int; pixels : string }
  | Motion_flow of Motion_flow.t
  | Keyframe_match of Keyframe_match.t
  | Camera_place of Camera_place.t
  | Upright_quads of Upright_quads.t
  | Ocr of Ocr.t
  | Pixel_shifts of Pixel_shifts.t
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

let gray_pixels_of_json what j =
  let* encoded = string_field what "pixels" j in
  let* height = int_field what "height" j in
  let* width = int_field what "width" j in
  match Base64.decode encoded with
  | None -> error "%s: pixels must be padded base64" what
  | Some pixels when String.length pixels <> width * height ->
      error "%s: %d pixels for %dx%d" what (String.length pixels) width height
  | Some pixels -> Ok (Gray_pixels { width; height; pixels })

let decode_with of_json wrap what j = Result.map wrap (of_json what j)

let result_decoders =
  [
    (Probe.color_stats_kind, color_stats_of_json);
    ( Probe.template_match_kind,
      decode_with template_fields (fun (score, x, y) ->
          Template_match { score; x; y }) );
    ( Probe.template_ncc_kind,
      decode_with template_fields (fun (score, x, y) ->
          Template_ncc { score; x; y }) );
    (Probe.color_count_kind, color_count_of_json);
    ( Probe.line_shares_kind,
      decode_with Line_shares.of_json (fun shares -> Line_shares shares) );
    ( Probe.find_kind,
      decode_with Blob_find.of_json (fun blobs -> Find { blobs }) );
    (Probe.gray_pixels_kind, gray_pixels_of_json);
    ( Probe.motion_flow_kind,
      decode_with Motion_flow.of_json (fun mf -> Motion_flow mf) );
    ( Probe.keyframe_match_kind,
      decode_with Keyframe_match.of_json (fun hits -> Keyframe_match hits) );
    ( Probe.camera_place_kind,
      decode_with Camera_place.of_json (fun place -> Camera_place place) );
    ( Probe.upright_quads_kind,
      decode_with Upright_quads.of_json (fun quads -> Upright_quads quads) );
    (Probe.ocr_kind, decode_with Ocr.of_json (fun text -> Ocr text));
    ( Probe.pixel_shifts_kind,
      decode_with Pixel_shifts.of_json (fun shifts -> Pixel_shifts shifts) );
  ]

let probe_result_of_json j =
  let what = "probe result" in
  let* kind = string_field what "kind" j in
  match List.assoc_opt kind result_decoders with
  | Some decode -> decode what j
  | None -> Ok (Other j)

let json_of_color_stats mean stddev =
  let f = [ ("mean", json_of_rgb mean); ("stddev", json_of_rgb stddev) ] in
  `Assoc (("kind", `String Probe.color_stats_kind) :: f)

let json_of_template_result kind score x y =
  let coords = [ ("score", `Float score); ("x", `Float x); ("y", `Float y) ] in
  `Assoc (("kind", `String kind) :: coords)

let json_of_color_count fraction mean =
  let m = Option.fold ~none:`Null ~some:json_of_rgb mean in
  `Assoc
    [
      ("kind", `String Probe.color_count_kind);
      ("fraction", `Float fraction);
      ("mean", m);
    ]

let json_of_probe_result = function
  | Color_stats { mean; stddev } -> json_of_color_stats mean stddev
  | Template_match { score; x; y } ->
      json_of_template_result Probe.template_match_kind score x y
  | Template_ncc { score; x; y } ->
      json_of_template_result Probe.template_ncc_kind score x y
  | Color_count { fraction; mean } -> json_of_color_count fraction mean
  | Line_shares shares -> Line_shares.to_json shares
  | Find { blobs } -> Blob_find.to_json blobs
  | Gray_pixels { width; height; pixels } ->
      `Assoc
        [
          ("kind", `String Probe.gray_pixels_kind);
          ("width", `Int width);
          ("height", `Int height);
          ("pixels", `String (Base64.encode pixels));
        ]
  | Motion_flow mf -> Motion_flow.to_json mf
  | Keyframe_match hits -> Keyframe_match.to_json hits
  | Camera_place place -> Camera_place.to_json place
  | Upright_quads quads -> Upright_quads.to_json quads
  | Ocr text -> Ocr.to_json text
  | Pixel_shifts shifts -> Pixel_shifts.to_json shifts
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
