(* Every shift is scored: 161 x 41 of them over at most 6400 pixels, a few
   tens of milliseconds, once a camera tap. *)

let id = "sv.far_band"
let box : Switch.Native_box.t = { x = 0; y = 0; w = 1920; h = 480 }
let shrink = 12
let width = box.w / shrink
let height = box.h / shrink

let probes ~picture =
  match Switch.Native_box.probe_box ~picture box with
  | None -> []
  | Some b -> (
      match
        Wire.scaled_gray_pixels_probe
          ~scale:(1. /. float_of_int shrink)
          ~id ~box:b ~delivery:Every
      with
      | Ok p -> [ p ]
      | Error _ -> [])

let fits (p : Gray_pgm.t) =
  p.width = width && p.height = height
  && String.length p.pixels = width * height

let read m =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels }) ->
      let p = { Gray_pgm.width; height; pixels } in
      if fits p then Some p else None
  | _ -> None

type reading = { yaw_deg : float; rise_px : int; score : float; margin : float }

let min_score = 0.5
let min_margin = 0.06

(* The least share of the band both views cover at a shift. *)
let overlap_share = 0.3

(* Matches this far apart across are told apart, band pixels. *)
let apart_px = 9

(* A band with less spread than this is flat (a fade, the sky alone). *)
let flat_sd = 4.

let floats (p : Gray_pgm.t) =
  Array.init (String.length p.pixels) (fun i ->
      float_of_int (Char.code (String.unsafe_get p.pixels i)))

let spread px =
  let n = float_of_int (Array.length px) in
  let mean = Array.fold_left ( +. ) 0. px /. n in
  Float.sqrt (Array.fold_left (fun a v -> a +. ((v -. mean) ** 2.)) 0. px /. n)

type sums = {
  mutable n : int;
  mutable p : float;
  mutable p2 : float;
  mutable q : float;
  mutable q2 : float;
  mutable pq : float;
}

let ncc_of s =
  let fn = float_of_int s.n in
  let var_p = s.p2 -. (s.p *. s.p /. fn)
  and var_q = s.q2 -. (s.q *. s.q /. fn) in
  if var_p <= 0. || var_q <= 0. then -1.
  else (s.pq -. (s.p *. s.q /. fn)) /. Float.sqrt (var_p *. var_q)

(* [current]'s row [y] against [reference]'s, the scene moved [dx] right and
   [dy] down: current (x, y) shows what reference (x - dx, y - dy) did. *)
let add_row s ~reference ~current (dx, dy) y =
  let row = y * width and src = (y - dy) * width in
  for x = max 0 dx to min width (width + dx) - 1 do
    let pv = reference.(src + x - dx) and qv = current.(row + x) in
    s.n <- s.n + 1;
    s.p <- s.p +. pv;
    s.p2 <- s.p2 +. (pv *. pv);
    s.q <- s.q +. qv;
    s.q2 <- s.q2 +. (qv *. qv);
    s.pq <- s.pq +. (pv *. qv)
  done

let score_at ~reference ~current (dx, dy) =
  let s = { n = 0; p = 0.; p2 = 0.; q = 0.; q2 = 0.; pq = 0. } in
  for y = max 0 dy to min height (height + dy) - 1 do
    add_row s ~reference ~current (dx, dy) y
  done;
  let least = overlap_share *. float_of_int (width * height) in
  if float_of_int s.n < least then -1. else ncc_of s

let shifts =
  let reach_x = width / 2 and reach_y = height / 2 in
  List.concat_map
    (fun dy ->
      List.init ((2 * reach_x) + 1) (fun i -> (i - reach_x, dy - reach_y)))
    (List.init ((2 * reach_y) + 1) Fun.id)

(* The best score more than [apart_px] across from [dx]; -1 with none. *)
let runner_up scored dx =
  List.fold_left
    (fun best (s, (x, _)) ->
      if abs (x - dx) > apart_px then Float.max best s else best)
    (-1.) scored

(* The peak's vertex across, from its neighbours' scores: a fraction of a band
   pixel either way. *)
let vertex ~left ~peak ~right =
  let curve = left -. (2. *. peak) +. right in
  if curve < 0. then 0.5 *. (left -. right) /. curve else 0.

let half_turn_deg = 180.
let degrees_of_radians = half_turn_deg /. Float.pi

let yaw_of_shift dx =
  let px = dx *. float_of_int shrink in
  -.Float.atan (px /. Yaw_compass.default_config.focal_px) *. degrees_of_radians

let best_of reference current =
  let scored = List.map (fun m -> (score_at ~reference ~current m, m)) shifts in
  let score, (dx, dy) =
    List.fold_left
      (fun ((bs, _) as best) ((s, _) as c) -> if s > bs then c else best)
      (-2., (0, 0))
      scored
  in
  let side d = score_at ~reference ~current (dx + d, dy) in
  let across =
    float_of_int dx +. vertex ~left:(side (-1)) ~peak:score ~right:(side 1)
  in
  {
    yaw_deg = yaw_of_shift across;
    rise_px = dy;
    score;
    margin = score -. runner_up scored dx;
  }

let matched reference current =
  let r = floats reference and c = floats current in
  if spread r < flat_sd || spread c < flat_sd then None else Some (best_of r c)

let locate ~reference ~current =
  if fits reference && fits current then matched reference current else None

let measure ~reference ~current =
  match locate ~reference ~current with
  | Some r when r.score >= min_score && r.margin >= min_margin -> Some r
  | _ -> None
