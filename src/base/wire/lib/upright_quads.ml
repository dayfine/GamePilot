open Json_fields

type json = Yojson.Safe.t
type point = float * float

type params = {
  line : point list;
  above : float;
  below : float;
  first_level : int;
  level_step : int;
  min_height : float;
  min_fit : float;
  scale : float;
  over : Blob_find.filter list;
  hsv : bool;
}

type quad = {
  left : float;
  right : float;
  top : float * float;
  bottom : float * float;
  level : int;
  fit : float;
  over : float option;
}

type t = quad list

let kind = "core.upright_quads@1"
let max_level = 255
let is_level v = v >= 1 && v <= max_level
let at_least_0 v = Float.is_finite v && v >= 0.

let rec ascending = function
  | (a, _) :: ((b, _) :: _ as rest) -> a < b && ascending rest
  | [ _ ] | [] -> true

let check (p : params) =
  let on_picture (x, y) = Float.is_finite x && Float.is_finite y in
  let rules =
    [
      ( p.line <> [] && List.for_all on_picture p.line && ascending p.line,
        "line needs points with x ascending" );
      (at_least_0 p.above && at_least_0 p.below, "above and below must be >= 0");
      ( is_level p.first_level && is_level p.level_step,
        "first_level and level_step must be in 1..255" );
      (at_least_0 p.min_height && p.min_height > 0., "min_height must be > 0");
      (at_least_0 p.min_fit && p.min_fit <= 1., "min_fit must be in 0..1");
      ( at_least_0 p.scale && p.scale > 0. && p.scale <= 1.,
        "scale must be in (0, 1]" );
      (List.for_all Blob_find.filter_ok p.over, "over has a range off 0..255");
    ]
  in
  match List.find_opt (fun (holds, _) -> not holds) rules with
  | Some (_, broken) -> error "%s: %s" kind broken
  | None -> Ok p

let params ?(over = []) ?(hsv = false) ~line ~above ~below ~first_level
    ~level_step ~min_height ~min_fit ~scale () =
  check
    {
      line;
      above;
      below;
      first_level;
      level_step;
      min_height;
      min_fit;
      scale;
      over;
      hsv;
    }

let list_of_json read what j =
  let* items = to_list what j in
  map_list (read what) items

let params_of_json what j =
  let* line = field what "line" j in
  let* line = list_of_json Blob_find.pair_of_json (what ^ ".line") line in
  let* above = float_field what "above" j in
  let* below = float_field what "below" j in
  let* first_level = int_field what "first_level" j in
  let* level_step = int_field what "level_step" j in
  let* min_height = float_field what "min_height" j in
  let* min_fit = float_field what "min_fit" j in
  let* scale = float_field what "scale" j in
  let* over =
    optional_field (list_of_json Blob_find.filter_of_json) what "over" j
  in
  let* hsv = optional_field Blob_find.space_of_json what "space" j in
  if over = Some [] then error "%s: over needs a range" what
  else
    params ?over ?hsv ~line ~above ~below ~first_level ~level_step ~min_height
      ~min_fit ~scale ()

let params_fields (p : params) =
  [
    ("line", `List (List.map Blob_find.json_of_pair p.line));
    ("above", `Float p.above);
    ("below", `Float p.below);
    ("first_level", `Int p.first_level);
    ("level_step", `Int p.level_step);
    ("min_height", `Float p.min_height);
    ("min_fit", `Float p.min_fit);
    ("scale", `Float p.scale);
  ]
  @ (if p.over = [] then []
     else [ ("over", `List (List.map Blob_find.json_of_filter p.over)) ])
  @ if p.hsv then [ ("space", `String "hsv") ] else []

let quad_of_json what j =
  let side name =
    let* v = field what name j in
    Blob_find.pair_of_json (what ^ "." ^ name) v
  in
  let* left = float_field what "left" j in
  let* right = float_field what "right" j in
  let* top = side "top" in
  let* bottom = side "bottom" in
  let* level = int_field what "level" j in
  let* fit = float_field what "fit" j in
  let+ over = optional_field to_float what "over" j in
  { left; right; top; bottom; level; fit; over }

let of_json what j =
  let* quads = list_field what "quads" j in
  map_list (quad_of_json (what ^ ".quads")) quads

let json_of_quad q =
  `Assoc
    ([
       ("left", `Float q.left);
       ("right", `Float q.right);
       ("top", Blob_find.json_of_pair q.top);
       ("bottom", Blob_find.json_of_pair q.bottom);
       ("level", `Int q.level);
       ("fit", `Float q.fit);
     ]
    @ Option.fold ~none:[]
        ~some:(fun share -> [ ("over", `Float share) ])
        q.over)

let to_json quads =
  `Assoc
    [ ("kind", `String kind); ("quads", `List (List.map json_of_quad quads)) ]
