let initial_box : Wire.box = { x = 0.440; y = 0.455; w = 0.112; h = 0.179 }
let hand_width = 0.071
let hand_height = 0.106

let hand_box (x, y) : Wire.box =
  {
    x = x -. (hand_width /. 2.0);
    y = y -. (hand_height /. 2.0);
    w = hand_width;
    h = hand_height;
  }

(* The search box grows to this many times the hand box, starting this many
   hand sizes up and left of it. *)
let expand_factor = 4.0
let expand_offset = 1.5

let expand_box (b : Wire.box) : Wire.box =
  let x = Float.max 0.0 (b.x -. (b.w *. expand_offset)) in
  let y = Float.max 0.0 (b.y -. (b.h *. expand_offset)) in
  {
    x;
    y;
    w = Float.min (b.w *. expand_factor) (1.0 -. x);
    h = Float.min (b.h *. expand_factor) (1.0 -. y);
  }

let centre (b : Wire.box) = (b.x +. (b.w /. 2.0), b.y +. (b.h /. 2.0))

let reached ~target (x, y) =
  let tx, ty = centre target in
  Float.abs (tx -. x) < target.w /. 2.0 && Float.abs (ty -. y) < target.h /. 2.0

(* The screen as 16 by 9 units; a distance of 4 units (a quarter of the width)
   takes the full push. *)
let screen_width_units = 16.0
let screen_height_units = 9.0
let push_per_unit = 0.25
let clamp v = Float.max (-1.0) (Float.min 1.0 v)

let push ~target (x, y) =
  let tx, ty = centre target in
  let dx = (tx -. x) *. screen_width_units in
  let dy = (ty -. y) *. screen_height_units in
  let distance = Float.sqrt ((dx *. dx) +. (dy *. dy)) in
  if distance = 0.0 then (0.0, 0.0)
  else
    let k = Float.min (distance *. push_per_unit) 1.0 /. distance in
    (clamp (dx *. k), -.clamp (dy *. k))
