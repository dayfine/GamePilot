open Json_fields

type json = Yojson.Safe.t
type filter = { low : int * int * int; high : int * int * int }

type params = {
  filters : filter list;
  min_area : float;
  max_area : float option;
  min_size : (float * float) option;
  max_size : (float * float) option;
  margin : float option;
  shape : string option;
  masked : bool;
  hsv : bool;
  ground : (filter list * float) option;
  ground_under : float option;
  open_size : (float * float) option;
}

type blob = {
  filter : int;
  x : float;
  y : float;
  w : float;
  h : float;
  fill : float;
  stray : float option;
  score : float option;
  overlap : float option;
  ground : float option;
}

let channel_max = 255
let in_channels c = c >= 0 && c <= channel_max

let filter_ok { low = lr, lg, lb; high = hr, hg, hb } =
  List.for_all in_channels [ lr; lg; lb; hr; hg; hb ]
  && lr <= hr && lg <= hg && lb <= hb

let ground_ok (filters, margin) =
  filters <> [] && List.for_all filter_ok filters && margin >= 1.

let pair_ok = function Some (w, h) -> w >= 0. && h >= 0. | None -> true

let check_ground (p : params) =
  if not (Option.fold ~none:true ~some:ground_ok p.ground) then
    Error "core.find@1: ground needs a filter in range and a margin >= 1"
  else if p.ground_under <> None && p.ground = None then
    Error "core.find@1: ground_under needs a ground"
  else if Option.fold ~none:false ~some:(fun b -> b < 0.) p.ground_under then
    Error "core.find@1: ground_under must be >= 0"
  else Ok p

let check p =
  let area_ok =
    p.min_area >= 1.
    && Option.fold ~none:true ~some:(fun m -> m >= p.min_area) p.max_area
  in
  if p.filters = [] then Error "core.find@1 needs a filter"
  else if not (List.for_all filter_ok p.filters) then
    Error "core.find@1: a filter's low end is above its high end or off 0..255"
  else if not area_ok then
    Error "core.find@1: min_area must be at least 1 and at most max_area"
  else if not (pair_ok p.min_size && pair_ok p.max_size) then
    Error "core.find@1: sizes must be >= 0"
  else if Option.fold ~none:false ~some:(fun m -> m < 0.) p.margin then
    Error "core.find@1: margin must be >= 0"
  else if not (pair_ok p.open_size) then Error "core.find@1: open must be >= 0"
  else check_ground p

let params ?max_area ?min_size ?max_size ?margin ?shape ?(masked = false)
    ?(hsv = false) ?ground ?ground_under ?open_size ~filters ~min_area () =
  check
    {
      filters;
      min_area;
      max_area;
      min_size;
      max_size;
      margin;
      shape;
      masked;
      hsv;
      ground;
      ground_under;
      open_size;
    }

let channels_of_json what j =
  let* l = to_list what j in
  let* l = map_list (to_int what) l in
  match l with
  | [ r; g; b ] -> Ok (r, g, b)
  | _ -> error "%s: expected [r, g, b]" what

let json_of_channels (r, g, b) = `List [ `Int r; `Int g; `Int b ]

let channels_field what name j =
  let* v = field what name j in
  channels_of_json (what ^ "." ^ name) v

(* Each decoder reads the last field first, as the record expression it
   replaces did, so the first error is the same. *)
let filter_of_json what j =
  let* high = channels_field what "max" j in
  let+ low = channels_field what "min" j in
  { low; high }

let pair_of_json what j =
  let* l = to_list what j in
  let* l = map_list (to_float what) l in
  match l with
  | [ a; b ] -> Ok (a, b)
  | _ -> error "%s: expected two numbers" what

let space_of_json what j =
  let* s = to_string what j in
  match s with
  | "hsv" -> Ok true
  | "rgb" -> Ok false
  | other -> error "%s: space must be rgb or hsv, got %s" what other

let ground_of_json what j =
  let* margin = float_field what "margin" j in
  let* filters = list_field what "filters" j in
  let+ filters = map_list (filter_of_json (what ^ ".filters")) filters in
  (filters, margin)

let params_of_json what j =
  let* open_size = optional_field pair_of_json what "open" j in
  let* ground_under = optional_field to_float what "ground_under" j in
  let* ground = optional_field ground_of_json what "ground" j in
  let* hsv = optional_field space_of_json what "space" j in
  let* masked = optional_field to_bool what "masked" j in
  let* shape = optional_field to_string what "shape" j in
  let* margin = optional_field to_float what "margin" j in
  let* max_size = optional_field pair_of_json what "max_size" j in
  let* min_size = optional_field pair_of_json what "min_size" j in
  let* max_area = optional_field to_float what "max_area" j in
  let* min_area = float_field what "min_area" j in
  let* filters = list_field what "filters" j in
  let+ filters = map_list (filter_of_json (what ^ ".filters")) filters in
  {
    filters;
    min_area;
    max_area;
    min_size;
    max_size;
    margin;
    shape;
    masked = Option.value ~default:false masked;
    hsv = Option.value ~default:false hsv;
    ground;
    ground_under;
    open_size;
  }

let json_of_filter { low; high } =
  `Assoc [ ("min", json_of_channels low); ("max", json_of_channels high) ]

let json_of_pair (w, h) = `List [ `Float w; `Float h ]
let some name encode = function Some v -> [ (name, encode v) ] | None -> []
let float_json v = `Float v

let json_of_ground (filters, margin) =
  `Assoc
    [
      ("filters", `List (List.map json_of_filter filters));
      ("margin", `Float margin);
    ]

let params_fields p =
  (if p.hsv then [ ("space", `String "hsv") ] else [])
  @ [
      ("filters", `List (List.map json_of_filter p.filters));
      ("min_area", `Float p.min_area);
    ]
  @ some "max_area" float_json p.max_area
  @ some "min_size" json_of_pair p.min_size
  @ some "max_size" json_of_pair p.max_size
  @ some "margin" float_json p.margin
  @ some "shape" (fun s -> `String s) p.shape
  @ (if p.masked then [ ("masked", `Bool true) ] else [])
  @ some "ground" json_of_ground p.ground
  @ some "ground_under" float_json p.ground_under
  @ some "open" json_of_pair p.open_size

let blob_of_json what j =
  let num name = float_field what name j in
  let num_opt name = optional_field to_float what name j in
  let* ground = num_opt "ground" in
  let* overlap = num_opt "overlap" in
  let* score = num_opt "score" in
  let* stray = num_opt "stray" in
  let* fill = num "fill" in
  let* h = num "h" in
  let* w = num "w" in
  let* y = num "y" in
  let* x = num "x" in
  let+ filter = int_field what "filter" j in
  { filter; x; y; w; h; fill; stray; score; overlap; ground }

let of_json what j =
  let* blobs = list_field what "blobs" j in
  map_list (blob_of_json (what ^ ".blobs")) blobs

let json_of_blob b =
  `Assoc
    ([
       ("filter", `Int b.filter);
       ("x", `Float b.x);
       ("y", `Float b.y);
       ("w", `Float b.w);
       ("h", `Float b.h);
       ("fill", `Float b.fill);
     ]
    @ some "stray" float_json b.stray
    @ some "score" float_json b.score
    @ some "overlap" float_json b.overlap
    @ some "ground" float_json b.ground)

let kind = "core.find@1"

let to_json blobs =
  `Assoc
    [ ("kind", `String kind); ("blobs", `List (List.map json_of_blob blobs)) ]
