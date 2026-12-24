open Json_fields

type json = Yojson.Safe.t

type params = {
  maps : string list;
  exclude : Keyframe_match.box list;
  focal : float;
  work_width : int;
  features : int;
  contrast : float;
  edge : float;
  clahe : float;
  ratio : float;
  ransac_px : float;
  guide_px : float list;
  guide_distance : float;
  inlier_px : float;
  min_dt_ms : float;
}

type camera = { x : float; y : float; z : float; yaw : float; tilt : float }

type hit = {
  camera : camera;
  inliers : int;
  matched : int;
  rival : int;
  roll : float;
  sd : camera;
}

type t = { seq : int; t_ms : float; hits : hit option list }

let kind = "core.camera_place@1"
let max_listed = 8
let min_work_width = 64
let max_work_width = 1920
let default_work_width = 640
let default_features = 2500
let default_contrast = 0.008
let default_edge = 15.
let default_clahe = 3.5
let default_ratio = 0.85
let default_ransac_px = 8.
let widest_guide_px = 14.
let middle_guide_px = 7.
let narrowest_guide_px = 4.
let default_guide_px = [ widest_guide_px; middle_guide_px; narrowest_guide_px ]
let default_guide_distance = 330.
let default_inlier_px = 3.
let positive x = Float.is_finite x && x > 0.
let listed l = l <> [] && List.length l <= max_listed

let check p =
  let sizes =
    [
      p.focal;
      p.contrast;
      p.edge;
      p.clahe;
      p.ransac_px;
      p.guide_distance;
      p.inlier_px;
    ]
  in
  let rules =
    [
      (listed p.maps, "maps needs 1..8 hashes");
      ( List.for_all Keyframe_match.unit_box p.exclude,
        "exclude boxes must lie in 0..1" );
      ( p.work_width >= min_work_width && p.work_width <= max_work_width,
        "work_width must be in 64..1920" );
      (p.features > 0, "features must be positive");
      (positive p.ratio && p.ratio < 1., "ratio must be in (0, 1)");
      ( listed p.guide_px && List.for_all positive p.guide_px,
        "guide_px needs 1..8 positive numbers" );
      ( List.for_all positive sizes,
        "focal, contrast, edge, clahe, ransac_px, guide_distance and inlier_px \
         must be positive" );
      ( Float.is_finite p.min_dt_ms && p.min_dt_ms >= 0.,
        "min_dt_ms must be finite and >= 0" );
    ]
  in
  match List.find_opt (fun (holds, _) -> not holds) rules with
  | Some (_, broken) -> error "%s: %s" kind broken
  | None -> Ok p

let params ?(exclude = []) ?(work_width = default_work_width)
    ?(features = default_features) ?(contrast = default_contrast)
    ?(edge = default_edge) ?(clahe = default_clahe) ?(ratio = default_ratio)
    ?(ransac_px = default_ransac_px) ?(guide_px = default_guide_px)
    ?(guide_distance = default_guide_distance) ?(inlier_px = default_inlier_px)
    ?(min_dt_ms = 0.) ~focal maps =
  check
    {
      maps;
      exclude;
      focal;
      work_width;
      features;
      contrast;
      edge;
      clahe;
      ratio;
      ransac_px;
      guide_px;
      guide_distance;
      inlier_px;
      min_dt_ms;
    }

let list_of_json read what j =
  let* items = to_list what j in
  map_list (read what) items

let params_of_json what j =
  let number name = optional_field to_float what name j in
  let* exclude =
    optional_field (list_of_json Keyframe_match.box_of_json) what "exclude" j
  in
  let* work_width = optional_field to_int what "work_width" j in
  let* features = optional_field to_int what "features" j in
  let* contrast = number "contrast" in
  let* edge = number "edge" in
  let* clahe = number "clahe" in
  let* ratio = number "ratio" in
  let* ransac_px = number "ransac_px" in
  let* guide_px = optional_field (list_of_json to_float) what "guide_px" j in
  let* guide_distance = number "guide_distance" in
  let* inlier_px = number "inlier_px" in
  let* min_dt_ms = number "min_dt_ms" in
  let* focal = float_field what "focal" j in
  let* maps = string_list_field what "maps" j in
  params ?exclude ?work_width ?features ?contrast ?edge ?clahe ?ratio ?ransac_px
    ?guide_px ?guide_distance ?inlier_px ?min_dt_ms ~focal maps

let json_of_floats l = `List (List.map (fun x -> `Float x) l)

let params_fields p =
  [
    ("maps", json_of_strings p.maps);
    ("exclude", `List (List.map Keyframe_match.json_of_box p.exclude));
    ("focal", `Float p.focal);
    ("work_width", `Int p.work_width);
    ("features", `Int p.features);
    ("contrast", `Float p.contrast);
    ("edge", `Float p.edge);
    ("clahe", `Float p.clahe);
    ("ratio", `Float p.ratio);
    ("ransac_px", `Float p.ransac_px);
    ("guide_px", json_of_floats p.guide_px);
    ("guide_distance", `Float p.guide_distance);
    ("inlier_px", `Float p.inlier_px);
    ("min_dt_ms", `Float p.min_dt_ms);
  ]

let sd_of_json what j =
  let* numbers = list_of_json to_float what j in
  match numbers with
  | [ x; y; z; yaw; tilt ] -> Ok { x; y; z; yaw; tilt }
  | _ -> error "%s.sd: expected [x, y, z, yaw, tilt]" what

let camera_of_json what j =
  let f name = float_field what name j in
  let* x = f "x" in
  let* y = f "y" in
  let* z = f "z" in
  let* yaw = f "yaw" in
  let+ tilt = f "tilt" in
  { x; y; z; yaw; tilt }

let hit_of_json what j =
  let* camera = camera_of_json what j in
  let* inliers = int_field what "inliers" j in
  let* matched = int_field what "matched" j in
  let* rival = int_field what "rival" j in
  let* roll = float_field what "roll" j in
  let* sd = field what "sd" j in
  let+ sd = sd_of_json what sd in
  { camera; inliers; matched; rival; roll; sd }

let hit_option_of_json what = function
  | `Null -> Ok None
  | j ->
      let+ hit = hit_of_json what j in
      Some hit

let of_json what j =
  let* seq = int_field what "seq" j in
  let* t_ms = float_field what "t_ms" j in
  let* hits = list_field what "hits" j in
  let+ hits = map_list (hit_option_of_json what) hits in
  { seq; t_ms; hits }

let json_of_hit { camera = c; inliers; matched; rival; roll; sd } =
  `Assoc
    [
      ("x", `Float c.x);
      ("y", `Float c.y);
      ("z", `Float c.z);
      ("yaw", `Float c.yaw);
      ("tilt", `Float c.tilt);
      ("inliers", `Int inliers);
      ("matched", `Int matched);
      ("rival", `Int rival);
      ("roll", `Float roll);
      ("sd", json_of_floats [ sd.x; sd.y; sd.z; sd.yaw; sd.tilt ]);
    ]

let to_json { seq; t_ms; hits } =
  let hits = List.map (Option.fold ~none:`Null ~some:json_of_hit) hits in
  `Assoc
    [
      ("kind", `String kind);
      ("seq", `Int seq);
      ("t_ms", `Float t_ms);
      ("hits", `List hits);
    ]
