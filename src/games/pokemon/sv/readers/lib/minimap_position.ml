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

let reference_pgm ({ width; height; pixels } : reference) : Gray_pgm.t =
  { width; height; pixels }

let of_pgm bytes =
  Result.map
    (fun ({ width; height; pixels } : Gray_pgm.t) -> { width; height; pixels })
    (Gray_pgm.decode bytes)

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

let with_patch m f =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels })
    when width > 0 && height > 0 && String.length pixels = width * height ->
      f ~patch_w:width ~patch_h:height ~pixels
  | _ -> None

let read_match ?around reference ~north_rad m =
  with_patch m (localize reference ~around ~north_rad)

let read_masked_match ~around reference ~north_rad m =
  with_patch m (fun ~patch_w ~patch_h ~pixels ->
      let icons =
        Some (Minimap_icons.mask ~width:patch_w ~height:patch_h pixels)
      in
      localize_with reference ~around:(Some around) ~patch_w ~patch_h ~pixels
        ~icons ~north_rad)

let read ?around reference ~north_rad m =
  match read_match ?around reference ~north_rad m with
  | Some { point; score } when score >= min_score -> Some point
  | _ -> None
