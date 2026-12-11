module Leg = Stick_walk.Map_leg

(* The point steered at lies [lookahead_ms] of travel ahead on the route. *)
let lookahead_ms = 1500

(* The route: [prev] then the points; segment [k] runs to point [k]. *)
type t = { corners : Leg.point array; radii : float array }

let make ~physics ~prev (waypoints : Leg.waypoint list) =
  let arrive = physics.Stick_walk.Move_physics.arrive_within in
  {
    corners =
      Array.of_list
        (prev :: List.map (fun (w : Leg.waypoint) -> w.pin) waypoints);
    radii =
      Array.of_list
        (List.map
           (fun (w : Leg.waypoint) -> Float.max arrive w.stop_radius)
           waypoints);
  }

let points r = Array.length r.radii

(* How far along segment [k] [p] lies: 0 at its start, 1 at its point. *)
let along r k (p : Leg.point) =
  let a = r.corners.(k) and b = r.corners.(k + 1) in
  let dx = b.x -. a.x and dy = b.y -. a.y in
  let len2 = (dx *. dx) +. (dy *. dy) in
  if len2 = 0. then 1.
  else (((p.x -. a.x) *. dx) +. ((p.y -. a.y) *. dy)) /. len2

let on_segment r k t : Leg.point =
  let a = r.corners.(k) and b = r.corners.(k + 1) in
  let t = Float.max 0. (Float.min 1. t) in
  { x = a.x +. (t *. (b.x -. a.x)); y = a.y +. (t *. (b.y -. a.y)) }

let nearest_segment r p =
  let best = ref 0 in
  for k = 1 to points r - 1 do
    let d k = Walk_reads.distance p (on_segment r k (along r k p)) in
    if d k < d !best then best := k
  done;
  !best

(* A point is passed within its radius, or once the read is past it along
   its segment; never stopped at. *)
let rec passed r k p =
  if k >= points r then k
  else if
    Walk_reads.distance p r.corners.(k + 1) <= r.radii.(k) || along r k p >= 1.
  then passed r (k + 1) p
  else k

let rec ahead r k (from : Leg.point) left =
  let b = r.corners.(k + 1) in
  let d = Walk_reads.distance from b in
  if d >= left || k + 1 >= points r then
    if d = 0. then b
    else
      let t = Float.min 1. (left /. d) in
      {
        x = from.x +. (t *. (b.x -. from.x));
        y = from.y +. (t *. (b.y -. from.y));
      }
  else ahead r (k + 1) b (left -. d)

(* The pursuit point: [lookahead_ms] of travel along the route from [p]'s
   foot on segment [k]. *)
let pursuit r ~physics k p =
  ahead r k
    (on_segment r k (along r k p))
    (Dead_reckoning.hold_px physics ~hold_ms:lookahead_ms)

let length_px r k (p : Leg.point) =
  let rec go k from acc =
    if k >= points r then acc
    else
      let b = r.corners.(k + 1) in
      go (k + 1) b (acc +. Walk_reads.distance from b)
  in
  go k p 0.
