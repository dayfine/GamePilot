(* The window is matched at three scales: every move about the expected one at a
   quarter of a map px's resolution, then the best few refined at a half and at
   one map px. The cursor sits still at the frame's centre while the map moves
   under it, so its square is left out of both windows. *)

let id = "sv.map_shift_pixels"
let box : Switch.Native_box.t = { x = 540; y = 276; w = 1125; h = 594 }
let frame_px_per_map_px = 3

let probes ~picture =
  match Switch.Native_box.probe_box ~picture box with
  | Some b -> [ Wire.gray_pixels_probe ~id ~box:b ~delivery:Latest ]
  | None -> []

type shift = { east : float; north : float; score : float; margin : float }

type limits = {
  cursor_half : int;  (** Half the cursor's square, map px. *)
  search_px : float;  (** The search's reach about the expected move... *)
  search_share : float;  (** ... plus this share of its larger axis. *)
  overlap_share : float;  (** The least share of the window both cover. *)
  flat_sd : float;  (** A window with less spread than this is flat. *)
  candidates : int;  (** Coarse matches refined. *)
  refine_px : int;  (** Each refinement's reach, px of its scale. *)
  apart_px : int;  (** Matches this far apart are told apart, map px. *)
}

let limits =
  {
    cursor_half = 28;
    search_px = 30.;
    search_share = 0.5;
    overlap_share = 0.25;
    flat_sd = 4.;
    candidates = 4;
    refine_px = 2;
    apart_px = 6;
  }

let min_score = 0.5
let min_margin = 0.05

(* The cursor's centre in the window, map px: the frame's centre. *)
let cursor_x =
  ((Switch.Native_box.frame_width / 2) - box.x) / frame_px_per_map_px

let cursor_y =
  ((Switch.Native_box.frame_height / 2) - box.y) / frame_px_per_map_px

let byte (p : Gray_pgm.t) i =
  float_of_int (Char.code (String.unsafe_get p.pixels i))

let block_mean (p : Gray_pgm.t) ~k x y =
  let sum = ref 0. in
  for j = 0 to k - 1 do
    for i = 0 to k - 1 do
      sum := !sum +. byte p ((((y * k) + j) * p.width) + (x * k) + i)
    done
  done;
  !sum /. float_of_int (k * k)

let window_of (p : Gray_pgm.t) =
  let k = frame_px_per_map_px in
  if
    p.width <> box.w || p.height <> box.h
    || String.length p.pixels <> box.w * box.h
  then None
  else
    let width = box.w / k and height = box.h / k in
    let pixels =
      String.init (width * height) (fun i ->
          let v = block_mean p ~k (i mod width) (i / width) in
          Char.chr (int_of_float (Float.round v)))
    in
    Some { Gray_pgm.width; height; pixels }

let read m =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      window_of { width; height; pixels }
  | _ -> None

(* One scale of a window: its pixels, and which of them the cursor's square
   covers. *)
type level = { w : int; h : int; px : float array; masked : bool array }

let under_cursor ~scale x y =
  let centre v = (float_of_int v +. 0.5) *. float_of_int scale in
  let near c v =
    Float.abs (centre v -. float_of_int c) <= float_of_int limits.cursor_half
  in
  near cursor_x x && near cursor_y y

let level_of (p : Gray_pgm.t) ~scale =
  let w = p.width / scale and h = p.height / scale in
  let px =
    Array.init (w * h) (fun i -> block_mean p ~k:scale (i mod w) (i / w))
  in
  let masked =
    Array.init (w * h) (fun i -> under_cursor ~scale (i mod w) (i / w))
  in
  { w; h; px; masked }

type sums = {
  mutable n : int;
  mutable p : float;
  mutable p2 : float;
  mutable q : float;
  mutable q2 : float;
  mutable pq : float;
}

let add s ~pv ~qv =
  s.n <- s.n + 1;
  s.p <- s.p +. pv;
  s.p2 <- s.p2 +. (pv *. pv);
  s.q <- s.q +. qv;
  s.q2 <- s.q2 +. (qv *. qv);
  s.pq <- s.pq +. (pv *. qv)

let ncc_of s =
  let fn = float_of_int s.n in
  let var_p = s.p2 -. (s.p *. s.p /. fn)
  and var_q = s.q2 -. (s.q *. s.q /. fn) in
  if var_p <= 0. || var_q <= 0. then -1.
  else (s.pq -. (s.p *. s.q /. fn)) /. Float.sqrt (var_p *. var_q)

(* The map moved [dx] right and [dy] down: [after]'s pixel (x, y) shows what
   [before]'s (x - dx, y - dy) did. *)
let add_row s ~before ~after (dx, dy) y =
  let row = y * after.w and src = (y - dy) * before.w in
  for x = max 0 dx to min after.w (after.w + dx) - 1 do
    let a = row + x and b = src + x - dx in
    if not (after.masked.(a) || before.masked.(b)) then
      add s ~pv:before.px.(b) ~qv:after.px.(a)
  done

let score_at ~before ~after (dx, dy) =
  let s = { n = 0; p = 0.; p2 = 0.; q = 0.; q2 = 0.; pq = 0. } in
  for y = max 0 dy to min after.h (after.h + dy) - 1 do
    add_row s ~before ~after (dx, dy) y
  done;
  let least = limits.overlap_share *. float_of_int (after.w * after.h) in
  if float_of_int s.n < least then -1. else ncc_of s

let square (cx, cy) r =
  List.concat_map
    (fun j -> List.init ((2 * r) + 1) (fun i -> (cx - r + i, cy - r + j)))
    (List.init ((2 * r) + 1) Fun.id)

let scored ~before ~after moves =
  List.map (fun m -> (score_at ~before ~after m, m)) moves
  |> List.sort (fun (a, _) (b, _) -> Float.compare b a)

(* The best moves, none within a pixel of a better one. *)
let distinct moves =
  let apart (x, y) (_, (x', y')) = abs (x - x') > 1 || abs (y - y') > 1 in
  List.fold_left
    (fun kept ((_, m) as c) ->
      if List.length kept < limits.candidates && List.for_all (apart m) kept
      then kept @ [ c ]
      else kept)
    [] moves

(* The best move at the next finer scale within [refine_px] of a coarser
   [move]. *)
let refine (before, after) (_, (dx, dy)) =
  match scored ~before ~after (square (2 * dx, 2 * dy) limits.refine_px) with
  | best :: _ -> best
  | [] -> (-1., (2 * dx, 2 * dy))

let spread (l : level) =
  let n = float_of_int (Array.length l.px) in
  let mean = Array.fold_left ( +. ) 0. l.px /. n in
  let var =
    Array.fold_left (fun a v -> a +. ((v -. mean) ** 2.)) 0. l.px /. n
  in
  Float.sqrt var

let coarse_scale = 4

(* The coarse search's square: the expected move in quarter px, reached by
   [search_px] plus [search_share] of its larger axis. *)
let coarse_square (east, north) =
  let reach =
    limits.search_px
    +. (limits.search_share *. Float.max (Float.abs east) (Float.abs north))
  in
  let q v = int_of_float (Float.round (v /. float_of_int coarse_scale)) in
  let r = int_of_float (Float.ceil (reach /. float_of_int coarse_scale)) in
  square (q (-.east), q north) r

(* The refined matches, best first. *)
let matches ~coarse:(before, after) ~half ~full expected =
  scored ~before ~after (coarse_square expected)
  |> distinct
  |> List.map (fun c -> refine full (refine half c))
  |> List.sort (fun (a, _) (b, _) -> Float.compare b a)

(* How far the best match outscores the best one more than [apart_px] from it;
   1 with none. *)
let margin = function
  | [] -> 0.
  | (best, (x, y)) :: rest -> (
      let far (_, (x', y')) =
        max (abs (x - x')) (abs (y - y')) > limits.apart_px
      in
      match List.find_opt far rest with
      | Some (score, _) -> best -. score
      | None -> 1.)

let best ~expected ~before ~after =
  let at scale = (level_of before ~scale, level_of after ~scale) in
  let found =
    matches ~coarse:(at coarse_scale) ~half:(at 2) ~full:(at 1) expected
  in
  match found with
  | (score, (dx, dy)) :: _ when score > -1. ->
      let east = -.float_of_int dx and north = float_of_int dy in
      Some { east; north; score; margin = margin found }
  | _ -> None

let flat (p : Gray_pgm.t) = spread (level_of p ~scale:1) < limits.flat_sd

let locate ~expected ~before ~after =
  let same_size =
    before.Gray_pgm.width = after.Gray_pgm.width && before.height = after.height
  in
  if same_size && not (flat before || flat after) then
    best ~expected ~before ~after
  else None

let measure ~expected ~before ~after =
  match locate ~expected ~before ~after with
  | Some s when s.score >= min_score && s.margin >= min_margin -> Some s
  | _ -> None
