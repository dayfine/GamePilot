open Json_fields

type json = Yojson.Safe.t
type vector = float * float * float
type plane = { up : vector; move_per_s : vector }

type params = {
  work_width : int;
  step : int;
  focal : float;
  planes : plane list;
  min_dt_ms : float;
}

type shift = { dx : float; dy : float; miss : float }

type t = {
  seq : int;
  t_ms : float;
  dt_ms : float;
  cols : int;
  rows : int;
  shifts : shift array;
}

let kind = "core.pixel_shifts@1"
let min_work_width = 64
let max_work_width = 640
let default_work_width = 320
let min_step = 2
let max_step = 32
let default_step = 4
let max_planes = 8
let unit_within = 0.01
let per_pixel = 16.
let finite (x, y, z) = List.for_all Float.is_finite [ x; y; z ]

let plane_holds { up = (x, y, z) as up; move_per_s } =
  let length = Float.sqrt ((x *. x) +. (y *. y) +. (z *. z)) in
  finite up && finite move_per_s && Float.abs (length -. 1.) <= unit_within

let check p =
  let rules =
    [
      ( p.work_width >= min_work_width && p.work_width <= max_work_width,
        "work_width must be in 64..640" );
      (p.step >= min_step && p.step <= max_step, "step must be in 2..32");
      (Float.is_finite p.focal && p.focal > 0., "focal must be positive");
      (List.length p.planes <= max_planes, "at most 8 planes");
      ( List.for_all plane_holds p.planes,
        "a plane needs a unit vector up and a finite move_per_s" );
      ( Float.is_finite p.min_dt_ms && p.min_dt_ms >= 0.,
        "min_dt_ms must be finite and >= 0" );
    ]
  in
  match List.find_opt (fun (holds, _) -> not holds) rules with
  | Some (_, broken) -> error "%s: %s" kind broken
  | None -> Ok p

let params ?(work_width = default_work_width) ?(step = default_step)
    ?(planes = []) ?(min_dt_ms = 0.) ~focal () =
  check { work_width; step; focal; planes; min_dt_ms }

let vector_field what name j =
  let* items = list_field what name j in
  let* numbers = map_list (to_float what) items in
  match numbers with
  | [ x; y; z ] -> Ok (x, y, z)
  | _ -> error "%s.%s: expected [x, y, z]" what name

let plane_of_json what j =
  let* up = vector_field what "up" j in
  let+ move_per_s = vector_field what "move_per_s" j in
  { up; move_per_s }

let planes_of_json what j =
  let* items = to_list what j in
  map_list (plane_of_json what) items

let params_of_json what j =
  let* work_width = optional_field to_int what "work_width" j in
  let* step = optional_field to_int what "step" j in
  let* planes = optional_field planes_of_json what "planes" j in
  let* min_dt_ms = optional_field to_float what "min_dt_ms" j in
  let* focal = float_field what "focal" j in
  params ?work_width ?step ?planes ?min_dt_ms ~focal ()

let json_of_vector (x, y, z) = `List [ `Float x; `Float y; `Float z ]

let json_of_plane { up; move_per_s } =
  `Assoc
    [ ("up", json_of_vector up); ("move_per_s", json_of_vector move_per_s) ]

let params_fields p =
  [
    ("focal", `Float p.focal);
    ("work_width", `Int p.work_width);
    ("step", `Int p.step);
    ("planes", `List (List.map json_of_plane p.planes));
    ("min_dt_ms", `Float p.min_dt_ms);
  ]

(* [count] numbers of [size] bytes each. *)
let bytes_field what name j ~size ~count =
  let* text = string_field what name j in
  match Base64.decode text with
  | Some bytes when String.length bytes = size * count -> Ok bytes
  | Some _ -> error "%s.%s: not one number for each point" what name
  | None -> error "%s.%s: not base64" what name

let of_json what j =
  let* seq = int_field what "seq" j in
  let* t_ms = float_field what "t_ms" j in
  let* dt_ms = float_field what "dt_ms" j in
  let* cols = int_field what "cols" j in
  let* rows = int_field what "rows" j in
  let* () = if cols > 0 && rows > 0 then Ok () else error "%s: no grid" what in
  let count = cols * rows in
  let* dx = bytes_field what "dx" j ~size:2 ~count in
  let* dy = bytes_field what "dy" j ~size:2 ~count in
  let+ miss = bytes_field what "miss" j ~size:1 ~count in
  let pixels sixteenths = float_of_int sixteenths /. per_pixel in
  let shift i =
    {
      dx = pixels (String.get_int16_le dx (2 * i));
      dy = pixels (String.get_int16_le dy (2 * i));
      miss = pixels (String.get_uint8 miss i);
    }
  in
  { seq; t_ms; dt_ms; cols; rows; shifts = Array.init count shift }

let whole_sixteenths ~least ~most pixels =
  int_of_float
    (Float.round (Float.min most (Float.max least (pixels *. per_pixel))))

let least_int16 = -32768.
let most_int16 = 32767.
let most_byte = 255.

let add_int16 bytes pixels =
  Buffer.add_int16_le bytes
    (whole_sixteenths ~least:least_int16 ~most:most_int16 pixels)

let add_byte bytes pixels =
  Buffer.add_uint8 bytes (whole_sixteenths ~least:0. ~most:most_byte pixels)

let text_of shifts ~add part =
  let bytes = Buffer.create (2 * Array.length shifts) in
  Array.iter (fun shift -> add bytes (part shift)) shifts;
  `String (Base64.encode (Buffer.contents bytes))

let to_json { seq; t_ms; dt_ms; cols; rows; shifts } =
  `Assoc
    [
      ("kind", `String kind);
      ("seq", `Int seq);
      ("t_ms", `Float t_ms);
      ("dt_ms", `Float dt_ms);
      ("cols", `Int cols);
      ("rows", `Int rows);
      ("dx", text_of shifts ~add:add_int16 (fun s -> s.dx));
      ("dy", text_of shifts ~add:add_int16 (fun s -> s.dy));
      ("miss", text_of shifts ~add:add_byte (fun s -> s.miss));
    ]
