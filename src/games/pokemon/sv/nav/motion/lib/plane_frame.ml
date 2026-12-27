type point = Recorded_path.point
type t = { at : point; heading : float }

let half_turn = 180.
let radians d = d *. Float.pi /. half_turn
let of_pose (p : Goal_walk.pose) = { at = (p.y, p.x); heading = p.heading }

let seen_from { at = x, y; heading } (along, across) =
  let c = cos (radians heading) and s = sin (radians heading) in
  let dx = along -. x and dy = across -. y in
  ((dx *. c) +. (dy *. s), (dy *. c) -. (dx *. s))

let placed { at = x, y; heading } (ahead, side) =
  let c = cos (radians heading) and s = sin (radians heading) in
  (x +. (ahead *. c) -. (side *. s), y +. (ahead *. s) +. (side *. c))

let carried ~from ~onto p = placed onto (seen_from from p)
let along_axes heading p = seen_from { at = (0., 0.); heading } p
