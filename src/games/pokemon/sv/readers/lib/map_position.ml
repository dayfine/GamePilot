type point = Minimap_position.point = { x : float; y : float }

type match_result = Minimap_position.match_result = {
  point : point;
  score : float;
}

let id = "sv.map_window_pixels"
let box : Switch.Native_box.t = { x = 400; y = 310; w = 1230; h = 480 }
let scale = 0.462
let min_score = 0.7

(* The cursor's centre and the box it and its N cover, in native pixels. *)
let cursor_x = 959.
let cursor_y = 539.
let cursor_box : Switch.Native_box.t = { x = 800; y = 400; w = 320; h = 240 }

let probes ~picture =
  match Switch.Native_box.probe_box ~picture box with
  | Some b -> [ Wire.gray_pixels_probe ~id ~box:b ~delivery:Latest ]
  | None -> []

let max_gray = 255

(* Shrinking: each output pixel is the mean of the source span it covers,
   partly covered pixels weighted by their share. *)

(* Source pixel [i]'s share of the span [a, b). *)
let share ~a ~b i =
  (i, Float.min b (float_of_int (i + 1)) -. Float.max a (float_of_int i))

let span ~src o =
  let inv = 1. /. scale in
  let a = float_of_int o *. inv in
  let b = Float.min (float_of_int (o + 1) *. inv) (float_of_int src) in
  let first = int_of_float a and last = int_of_float (Float.ceil b) - 1 in
  List.init (max 0 (last - first + 1)) (fun k -> share ~a ~b (first + k))

let spans ~src ~dst = Array.init dst (span ~src)

let span_mean get span =
  let sum, weight =
    List.fold_left
      (fun (s, w) (i, share) -> (s +. (share *. get i), w +. share))
      (0., 0.) span
  in
  if weight > 0. then sum /. weight else 0.

let shrink ({ width; height; pixels } : Gray_pgm.t) : Gray_pgm.t =
  let out_w = int_of_float (Float.round (float_of_int width *. scale)) in
  let out_h = int_of_float (Float.round (float_of_int height *. scale)) in
  let cols = spans ~src:width ~dst:out_w in
  let rows = spans ~src:height ~dst:out_h in
  let source x y = float_of_int (Char.code pixels.[(y * width) + x]) in
  let across =
    Array.init height (fun y ->
        Array.map (fun span -> span_mean (fun x -> source x y) span) cols)
  in
  let byte x y =
    let v = span_mean (fun row -> across.(row).(x)) rows.(y) in
    Char.chr (max 0 (min max_gray (int_of_float (Float.round v))))
  in
  let out = Bytes.create (out_w * out_h) in
  for y = 0 to out_h - 1 do
    for x = 0 to out_w - 1 do
      Bytes.set out ((y * out_w) + x) (byte x y)
    done
  done;
  { width = out_w; height = out_h; pixels = Bytes.to_string out }

(* Where the player sits in the shrunk window, and whether a shrunk pixel
   lies under the cursor. *)
let player_dx = (cursor_x -. float_of_int box.x) *. scale
let player_dy = (cursor_y -. float_of_int box.y) *. scale

let under_cursor sx sy =
  let nx = float_of_int box.x +. ((float_of_int sx +. 0.5) /. scale) in
  let ny = float_of_int box.y +. ((float_of_int sy +. 0.5) /. scale) in
  let c = cursor_box in
  nx >= float_of_int c.x
  && nx < float_of_int (c.x + c.w)
  && ny >= float_of_int c.y
  && ny < float_of_int (c.y + c.h)

type sample = { dx : int; dy : int; v : float }

let samples (w : Gray_pgm.t) ~step =
  let acc = ref [] in
  for sy = 0 to (w.height - 1) / step do
    for sx = 0 to (w.width - 1) / step do
      let x = sx * step and y = sy * step in
      if not (under_cursor x y) then
        let v = float_of_int (Char.code w.pixels.[(y * w.width) + x]) in
        acc := { dx = x; dy = y; v } :: !acc
    done
  done;
  Array.of_list !acc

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

let reference_at (r : Gray_pgm.t) rx ry =
  if rx >= 0 && rx < r.width && ry >= 0 && ry < r.height then
    Some
      (float_of_int
         (Char.code (String.unsafe_get r.pixels ((ry * r.width) + rx))))
  else None

(* The window's samples with its top-left at (tx, ty) on the reference; under
   half of them on it scores -1. *)
let ncc_at r samples tx ty =
  let s = { n = 0; p = 0.; p2 = 0.; q = 0.; q2 = 0.; pq = 0. } in
  let sample { dx; dy; v } =
    Option.iter (fun qv -> add s ~pv:v ~qv) (reference_at r (tx + dx) (ty + dy))
  in
  Array.iter sample samples;
  if s.n * 2 < Array.length samples then -1. else ncc_of s

type bounds = { x0 : int; x1 : int; y0 : int; y1 : int }

let best_in r samples b ~stride =
  let best = ref (b.x0, b.y0, -2.) in
  let y = ref b.y0 in
  while !y <= b.y1 do
    let x = ref b.x0 in
    while !x <= b.x1 do
      let score = ncc_at r samples !x !y in
      let _, _, top = !best in
      if score > top then best := (!x, !y, score);
      x := !x + stride
    done;
    y := !y + stride
  done;
  !best

let coarse_step = 4
let fine_step = 2
let fine_radius = 6

let around_bounds ({ x; y } : point) radius =
  let tx = int_of_float (Float.round (x -. player_dx))
  and ty = int_of_float (Float.round (y -. player_dy)) in
  let r = int_of_float (Float.ceil radius) in
  { x0 = tx - r; x1 = tx + r; y0 = ty - r; y1 = ty + r }

let locate ~around:(hint, radius) reference (window : Gray_pgm.t) =
  let r = Minimap_position.reference_pgm reference in
  let coarse = samples window ~step:coarse_step in
  let fine = samples window ~step:fine_step in
  if Array.length coarse = 0 then None
  else
    let cx, cy, _ =
      best_in r coarse (around_bounds hint radius) ~stride:coarse_step
    in
    let fine_bounds =
      {
        x0 = cx - fine_radius;
        x1 = cx + fine_radius;
        y0 = cy - fine_radius;
        y1 = cy + fine_radius;
      }
    in
    match best_in r fine fine_bounds ~stride:1 with
    | _, _, score when score <= -1. -> None
    | fx, fy, score ->
        let point =
          { x = float_of_int fx +. player_dx; y = float_of_int fy +. player_dy }
        in
        Some { point; score }

let read_match ~around reference m =
  match Effects.probe m id with
  | Some (Wire.Gray_pixels { width; height; pixels })
    when width = box.w && height = box.h
         && String.length pixels = width * height ->
      locate ~around reference (shrink { width; height; pixels })
  | _ -> None

let read ~around reference m =
  match read_match ~around reference m with
  | Some { point; score } when score >= min_score -> Some point
  | _ -> None
