type point = { x : float; y : float }
type match_result = { point : point; score : float }
type reference = { width : int; height : int; pixels : string }

let id = "sv.minimap_pixels"
let radius = 115
let side = 2 * radius
let centre_x = 1740
let centre_y = 899

let box : Switch.Native_box.t =
  { x = centre_x - radius; y = centre_y - radius; w = side; h = side }

let poco_path_reference = "src/games/pokemon/sv/assets/maps/poco_path.pgm"
let min_score = 0.28

let probes ~picture =
  match Switch.Native_box.probe_box ~picture box with
  | Some b -> [ Wire.gray_pixels_probe ~id ~box:b ~delivery:Every ]
  | None -> []

let reference_size r = (r.width, r.height)

(* Binary PGM (P5) parser: magic, width, height, maxval (255), single whitespace
   byte, then width * height raw 8-bit pixels. *)
let is_ws = function ' ' | '\t' | '\r' | '\n' -> true | _ -> false

let rec skip_ws_and_comments s len i =
  if i >= len then i
  else if is_ws s.[i] then skip_ws_and_comments s len (i + 1)
  else if s.[i] = '#' then
    let rec to_eol j =
      if j >= len then len else if s.[j] = '\n' then j + 1 else to_eol (j + 1)
    in
    skip_ws_and_comments s len (to_eol (i + 1))
  else i

let read_token s len i =
  let start = skip_ws_and_comments s len i in
  let rec stop j =
    if j >= len || is_ws s.[j] || s.[j] = '#' then j else stop (j + 1)
  in
  let end_ = stop start in
  if end_ = start then None else Some (String.sub s start (end_ - start), end_)

let ( let* ) = Result.bind

let read_int_token s len i label =
  match read_token s len i with
  | None -> Error ("PGM missing " ^ label)
  | Some (tok, next) -> (
      match int_of_string_opt tok with
      | Some n when n > 0 -> Ok (n, next)
      | _ -> Error ("PGM invalid " ^ label ^ ": " ^ tok))

let pgm_maxval = 255

let of_pgm bytes =
  let len = String.length bytes in
  let* magic, i1 =
    match read_token bytes len 0 with
    | Some ("P5", next) -> Ok ("P5", next)
    | _ -> Error "PGM header must start with P5"
  in
  ignore magic;
  let* width, i2 = read_int_token bytes len i1 "width" in
  let* height, i3 = read_int_token bytes len i2 "height" in
  let* maxval, i4 = read_int_token bytes len i3 "maxval" in
  if maxval <> pgm_maxval then Error "PGM maxval must be 255"
  else if i4 >= len || not (is_ws bytes.[i4]) then
    Error "PGM missing separator before pixel data"
  else
    let data_start = i4 + 1 in
    let expected = width * height in
    if len - data_start <> expected then
      Error
        (Printf.sprintf "PGM pixel length %d does not match %dx%d"
           (len - data_start) width height)
    else Ok { width; height; pixels = String.sub bytes data_start expected }

type sample = { ux : int; uy : int; dp : float }
type ring_samples = { samples : sample array; norm : float }

let inner_radius = 38
let outer_radius = 105
let edge_margin = 60
let inner_r2 = inner_radius * inner_radius
let outer_r2 = outer_radius * outer_radius
let cone_slope = 0.85
let in_view_cone sx sy = sy < 0. && Float.abs sx < -.sy *. cone_slope

let patch_byte ~patch_w ~patch_h ~pixels ~icons sx sy =
  let px = (patch_w / 2) + int_of_float (Float.round sx) in
  let py = (patch_h / 2) + int_of_float (Float.round sy) in
  if px < 0 || px >= patch_w || py < 0 || py >= patch_h then None
  else if match icons with Some m -> m.((py * patch_w) + px) | None -> false
  then None
  else Some (float_of_int (Char.code pixels.[(py * patch_w) + px]))

let sample_pixel ~patch_w ~patch_h ~pixels ~icons ~cos_t ~sin_t ux uy =
  let r2 = (ux * ux) + (uy * uy) in
  let fux = float_of_int ux and fuy = float_of_int uy in
  let sx = (fux *. cos_t) -. (fuy *. sin_t) in
  let sy = (fux *. sin_t) +. (fuy *. cos_t) in
  if r2 < inner_r2 || r2 > outer_r2 || in_view_cone sx sy then None
  else patch_byte ~patch_w ~patch_h ~pixels ~icons sx sy

let centered_samples raw count =
  let mean =
    List.fold_left (fun acc (_, _, v) -> acc +. v) 0. raw /. float_of_int count
  in
  let arr =
    Array.of_list (List.map (fun (ux, uy, v) -> { ux; uy; dp = v -. mean }) raw)
  in
  let sum_sq = Array.fold_left (fun acc s -> acc +. (s.dp *. s.dp)) 0. arr in
  if sum_sq <= 0. then None
  else Some { samples = arr; norm = Float.sqrt sum_sq }

let normalize_samples raw =
  match List.length raw with 0 -> None | count -> centered_samples raw count

let build_samples ~patch_w ~patch_h ~pixels ~icons ~north_rad ~step =
  let cos_t = Float.cos north_rad and sin_t = Float.sin north_rad in
  let raw = ref [] in
  let uy = ref (-outer_radius) in
  while !uy <= outer_radius do
    let ux = ref (-outer_radius) in
    while !ux <= outer_radius do
      (match
         sample_pixel ~patch_w ~patch_h ~pixels ~icons ~cos_t ~sin_t !ux !uy
       with
      | Some v -> raw := (!ux, !uy, v) :: !raw
      | None -> ());
      ux := !ux + step
    done;
    uy := !uy + step
  done;
  normalize_samples !raw

let ncc_at_interior (r : reference) (rs : ring_samples) cx cy =
  let n = Array.length rs.samples in
  let ref_px = r.pixels and ref_w = r.width in
  let sum_q = ref 0. and sum_q2 = ref 0. and sum_pq = ref 0. in
  for k = 0 to n - 1 do
    let s = Array.unsafe_get rs.samples k in
    let idx = ((cy + s.uy) * ref_w) + (cx + s.ux) in
    let q = float_of_int (Char.code (String.unsafe_get ref_px idx)) in
    sum_q := !sum_q +. q;
    sum_q2 := !sum_q2 +. (q *. q);
    sum_pq := !sum_pq +. (s.dp *. q)
  done;
  let fn = float_of_int n in
  let var_q = !sum_q2 -. (!sum_q *. !sum_q /. fn) in
  if var_q <= 0. then -1. else !sum_pq /. (rs.norm *. Float.sqrt var_q)

let ncc_of_sums ~count ~sum_p ~sum_p2 ~sum_q ~sum_q2 ~sum_pq =
  let fn = float_of_int count in
  let var_p = sum_p2 -. (sum_p *. sum_p /. fn) in
  let var_q = sum_q2 -. (sum_q *. sum_q /. fn) in
  if var_p <= 0. || var_q <= 0. then -1.
  else (sum_pq -. (sum_p *. sum_q /. fn)) /. Float.sqrt (var_p *. var_q)

let ncc_at_edge (r : reference) (rs : ring_samples) cx cy =
  let n = Array.length rs.samples in
  let ref_px = r.pixels and ref_w = r.width and ref_h = r.height in
  let sum_p = ref 0. and sum_p2 = ref 0. and sum_q = ref 0. in
  let sum_q2 = ref 0. and sum_pq = ref 0. and count = ref 0 in
  for k = 0 to n - 1 do
    let s = Array.unsafe_get rs.samples k in
    let rx = cx + s.ux and ry = cy + s.uy in
    if rx >= 0 && rx < ref_w && ry >= 0 && ry < ref_h then (
      let q =
        float_of_int (Char.code (String.unsafe_get ref_px ((ry * ref_w) + rx)))
      in
      sum_p := !sum_p +. s.dp;
      sum_p2 := !sum_p2 +. (s.dp *. s.dp);
      sum_q := !sum_q +. q;
      sum_q2 := !sum_q2 +. (q *. q);
      sum_pq := !sum_pq +. (s.dp *. q);
      incr count)
  done;
  if !count * 2 < n then -1.
  else
    ncc_of_sums ~count:!count ~sum_p:!sum_p ~sum_p2:!sum_p2 ~sum_q:!sum_q
      ~sum_q2:!sum_q2 ~sum_pq:!sum_pq

let is_interior (r : reference) cx cy =
  cx >= outer_radius
  && cx < r.width - outer_radius
  && cy >= outer_radius
  && cy < r.height - outer_radius

let ncc_at (r : reference) (rs : ring_samples) cx cy =
  if is_interior r cx cy then ncc_at_interior r rs cx cy
  else ncc_at_edge r rs cx cy

type bounds = { min_x : int; max_x : int; min_y : int; max_y : int }

let clamp lo hi v = max lo (min hi v)

let search_bounds (r : reference) ~around =
  let lo_x = edge_margin and hi_x = r.width - 1 - edge_margin in
  let lo_y = edge_margin and hi_y = r.height - 1 - edge_margin in
  if lo_x > hi_x || lo_y > hi_y then None
  else
    match around with
    | None -> Some { min_x = lo_x; max_x = hi_x; min_y = lo_y; max_y = hi_y }
    | Some ({ x; y }, rad) ->
        let ir = int_of_float (Float.ceil rad) in
        let cx = int_of_float (Float.round x)
        and cy = int_of_float (Float.round y) in
        let min_x = clamp lo_x hi_x (cx - ir)
        and max_x = clamp lo_x hi_x (cx + ir)
        and min_y = clamp lo_y hi_y (cy - ir)
        and max_y = clamp lo_y hi_y (cy + ir) in
        Some { min_x; max_x; min_y; max_y }

let search_grid r rs b ~stride =
  let best_score = ref (-2.) in
  let best_x = ref b.min_x and best_y = ref b.min_y in
  let y = ref b.min_y in
  while !y <= b.max_y do
    let x = ref b.min_x in
    while !x <= b.max_x do
      let score = ncc_at r rs !x !y in
      if score > !best_score then (
        best_score := score;
        best_x := !x;
        best_y := !y);
      x := !x + stride
    done;
    y := !y + stride
  done;
  (!best_x, !best_y, !best_score)

let coarse_step = 4
let coarse_stride = 4
let fine_step = 2
let fine_radius = 6

let fine_bounds_around r cx cy =
  let lo_x = edge_margin and hi_x = r.width - 1 - edge_margin in
  let lo_y = edge_margin and hi_y = r.height - 1 - edge_margin in
  {
    min_x = clamp lo_x hi_x (cx - fine_radius);
    max_x = clamp lo_x hi_x (cx + fine_radius);
    min_y = clamp lo_y hi_y (cy - fine_radius);
    max_y = clamp lo_y hi_y (cy + fine_radius);
  }

let ( let*? ) = Option.bind

let localize_with r ~around ~patch_w ~patch_h ~pixels ~icons ~north_rad =
  let*? coarse_bounds = search_bounds r ~around in
  let*? coarse_rs =
    build_samples ~patch_w ~patch_h ~pixels ~icons ~north_rad ~step:coarse_step
  in
  let cx, cy, _ = search_grid r coarse_rs coarse_bounds ~stride:coarse_stride in
  let*? fine_rs =
    build_samples ~patch_w ~patch_h ~pixels ~icons ~north_rad ~step:fine_step
  in
  let fx, fy, score =
    search_grid r fine_rs (fine_bounds_around r cx cy) ~stride:1
  in
  Some { point = { x = float_of_int fx; y = float_of_int fy }; score }

let gap a b = Float.hypot (a.x -. b.x) (a.y -. b.y)

let corrects ~whole masked =
  Option.fold ~none:false masked ~some:(fun m ->
      Minimap_icons.masked_wins ~masked_score:m.score
        ~moved:(Option.map (fun w -> gap m.point w.point) whole))

let localize r ~around ~patch_w ~patch_h ~pixels ~north_rad =
  let whole =
    localize_with r ~around ~patch_w ~patch_h ~pixels ~icons:None ~north_rad
  in
  match whole with
  | Some m when m.score >= Minimap_icons.weak_score -> whole
  | _ ->
      let icons =
        Some (Minimap_icons.mask ~width:patch_w ~height:patch_h pixels)
      in
      let masked =
        localize_with r ~around ~patch_w ~patch_h ~pixels ~icons ~north_rad
      in
      if corrects ~whole masked then masked else whole

let read_match ?around reference ~north_rad m =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels })
    when width > 0 && height > 0 && String.length pixels = width * height ->
      localize reference ~around ~patch_w:width ~patch_h:height ~pixels
        ~north_rad
  | _ -> None

let read ?around reference ~north_rad m =
  match read_match ?around reference ~north_rad m with
  | Some { point; score } when score >= min_score -> Some point
  | _ -> None
