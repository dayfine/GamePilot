module Leg = Stick_walk.Map_leg

type t = Leg.point * Leg.point

let distance_between (a : Leg.point) (b : Leg.point) =
  Float.hypot (a.x -. b.x) (a.y -. b.y)

let along ((a, b) : t) share : Leg.point =
  { x = a.x +. (share *. (b.x -. a.x)); y = a.y +. (share *. (b.y -. a.y)) }

(* The share of the way from the line's first point to its second that lies
   nearest [p], kept on the line. *)
let nearest_share ((a, b) : t) (p : Leg.point) =
  let length = distance_between a b in
  if length = 0. then 0.
  else
    let dot =
      ((p.x -. a.x) *. (b.x -. a.x)) +. ((p.y -. a.y) *. (b.y -. a.y))
    in
    Float.min 1. (Float.max 0. (dot /. (length *. length)))

let nearest line p = along line (nearest_share line p)
let distance line p = distance_between p (nearest line p)
let off_line_px = 8.0
let ahead_px = 15.0

(* The point {!ahead_px} past [p]'s nearest, short of the line's end. *)
let ahead (((a, b) : t) as line) p =
  let share = nearest_share line p +. (ahead_px /. distance_between a b) in
  if share >= 1. then None else Some (along line share)

let rejoin (((a, b) : t) as line) p =
  if distance_between a b = 0. || distance line p <= off_line_px then None
  else ahead line p

let rejoin_waypoint line (w : Leg.waypoint) p : Leg.waypoint option =
  Option.map
    (fun pin -> { Leg.name = w.name ^ " (line)"; pin; stop_radius = 0. })
    (rejoin line p)

let point_text (p : Leg.point) = Printf.sprintf "(%.1f, %.1f)" p.x p.y

let rejoin_text (p : Leg.point option) (back : Leg.waypoint) =
  Printf.sprintf "%s is off the leg's line: back onto it at %s first."
    (Option.fold ~none:"none" ~some:point_text p)
    (point_text back.pin)
