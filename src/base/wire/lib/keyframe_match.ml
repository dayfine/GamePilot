open Json_fields

type json = Yojson.Safe.t
type box = { x : float; y : float; w : float; h : float }

type params = {
  references : string list;
  exclude : box list;
  work_width : int;
  features : int;
  ratio : float;
  ransac_px : float;
  min_dt_ms : float;
}

type hit = { inliers : int; dx : float; dy : float; scale : float; rot : float }
type t = hit list

let kind = "core.keyframe_match@1"
let max_references = 8
let min_work_width = 64
let max_work_width = 1920
let default_work_width = 640
let default_features = 1500
let default_ratio = 0.75
let default_ransac_px = 6.0
let positive x = Float.is_finite x && x > 0.

let unit_box b =
  b.x >= 0. && b.y >= 0. && b.w > 0. && b.h > 0.
  && b.x +. b.w <= 1. +. Float.epsilon
  && b.y +. b.h <= 1. +. Float.epsilon

let check_bounds p =
  if p.work_width < min_work_width || p.work_width > max_work_width then
    Error (kind ^ ": work_width must be in 64..1920")
  else if p.features < 1 then Error (kind ^ ": features must be positive")
  else if not (positive p.ratio && p.ratio < 1.) then
    Error (kind ^ ": ratio must be in (0, 1)")
  else if not (positive p.ransac_px) then
    Error (kind ^ ": ransac_px must be positive")
  else if not (Float.is_finite p.min_dt_ms && p.min_dt_ms >= 0.) then
    Error (kind ^ ": min_dt_ms must be finite and >= 0")
  else Ok p

let check p =
  let n = List.length p.references in
  if n < 1 || n > max_references then
    Error (kind ^ ": references needs 1..8 hashes")
  else if not (List.for_all unit_box p.exclude) then
    Error (kind ^ ": exclude boxes must lie in 0..1")
  else check_bounds p

let params ?(exclude = []) ?(work_width = default_work_width)
    ?(features = default_features) ?(ratio = default_ratio)
    ?(ransac_px = default_ransac_px) ?(min_dt_ms = 0.) references =
  check
    { references; exclude; work_width; features; ratio; ransac_px; min_dt_ms }

let box_of_json what j =
  let f = float_field what in
  let* h = f "h" j in
  let* w = f "w" j in
  let* y = f "y" j in
  let+ x = f "x" j in
  { x; y; w; h }

let json_of_box { x; y; w; h } =
  `Assoc [ ("x", `Float x); ("y", `Float y); ("w", `Float w); ("h", `Float h) ]

let exclude_of_json what j =
  let* items = to_list what j in
  map_list (box_of_json what) items

let params_of_json what j =
  let* min_dt_ms = optional_field to_float what "min_dt_ms" j in
  let* ransac_px = optional_field to_float what "ransac_px" j in
  let* ratio = optional_field to_float what "ratio" j in
  let* features = optional_field to_int what "features" j in
  let* work_width = optional_field to_int what "work_width" j in
  let* exclude = optional_field exclude_of_json what "exclude" j in
  let* references = string_list_field what "references" j in
  params ?exclude ?work_width ?features ?ratio ?ransac_px ?min_dt_ms references

let params_fields p =
  [
    ("references", json_of_strings p.references);
    ("exclude", `List (List.map json_of_box p.exclude));
    ("work_width", `Int p.work_width);
    ("features", `Int p.features);
    ("ratio", `Float p.ratio);
    ("ransac_px", `Float p.ransac_px);
    ("min_dt_ms", `Float p.min_dt_ms);
  ]

let hit_of_json what j =
  let f = float_field what in
  let* rot = f "rot" j in
  let* scale = f "scale" j in
  let* dy = f "dy" j in
  let* dx = f "dx" j in
  let+ inliers = int_field what "inliers" j in
  { inliers; dx; dy; scale; rot }

let of_json what j =
  let* hits = list_field what "hits" j in
  map_list (hit_of_json what) hits

let json_of_hit h =
  `Assoc
    [
      ("inliers", `Int h.inliers);
      ("dx", `Float h.dx);
      ("dy", `Float h.dy);
      ("scale", `Float h.scale);
      ("rot", `Float h.rot);
    ]

let to_json hits =
  `Assoc [ ("kind", `String kind); ("hits", `List (List.map json_of_hit hits)) ]
