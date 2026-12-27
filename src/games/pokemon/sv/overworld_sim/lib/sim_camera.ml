open Sim_geometry

type t = { heading : float; tilt : float }

(* A push this small moves nothing. *)
let still = 0.09

type rate = { at : float; deg_per_s : float }

(* A full push up or down, by how far down the camera looks. The same measured
   figures as {!Sv_motion.Motion}'s, stated anew. *)
let tilt_rates =
  [
    { at = 12.; deg_per_s = 140. };
    { at = 24.; deg_per_s = 93.5 };
    { at = 36.; deg_per_s = 56. };
    { at = 45.; deg_per_s = 9.4 };
  ]

let highest = -10.
let lowest = 43.
let ms_per_s = 1000.

let rec tilt_rate tilt = function
  | a :: _ when tilt <= a.at -> a.deg_per_s
  | a :: b :: _ when tilt < b.at ->
      let share = (tilt -. a.at) /. (b.at -. a.at) in
      a.deg_per_s +. (share *. (b.deg_per_s -. a.deg_per_s))
  | [ last ] -> last.deg_per_s
  | _ :: rest -> tilt_rate tilt rest
  | [] -> 0.

let after t ~right:(side, up) ~dt_ms =
  if Float.hypot side up <= still then t
  else
    let turned = side *. Sv_rules.Camera_turn.deg_per_ms *. dt_ms
    and raised = up *. tilt_rate t.tilt tilt_rates *. dt_ms /. ms_per_s in
    {
      heading = t.heading +. turned;
      tilt = Float.min lowest (Float.max highest (t.tilt -. raised));
    }

type view = { behind : float; height : float }

let foot t ~behind ~player = sub player (scale behind (dir t.heading))

type size = { tall : float; wide : float; base : float }
type box = { left : float; top : float; w : float; h : float }

let focal = Sv_rules.Camera_focal.full_hd_px
let middle = { x = 960.; y = 540. }

(* Where a thing still is in the picture: its middle and its feet. *)
type edges = {
  left_most : float;
  right_most : float;
  highest_row : float;
  lowest_row : float;
}

let edges =
  { left_most = 20.; right_most = 1900.; highest_row = 20.; lowest_row = 1060. }

(* Nearer than this to the camera nothing is shown. *)
let nearest = 0.1
let half = 0.5

let shown t view ~player ~at size =
  let from_camera = sub at (foot t ~behind:view.behind ~player) in
  let ahead = dot from_camera (dir t.heading)
  and side = dot from_camera (dir (right_of t.heading))
  and under = view.height -. size.base
  and down = radians t.tilt in
  let depth = (ahead *. cos down) +. (under *. sin down) in
  let px far = focal *. far /. depth in
  let x = middle.x +. px side
  and feet = middle.y +. px ((under *. cos down) -. (ahead *. sin down)) in
  let in_picture =
    x >= edges.left_most && x <= edges.right_most && feet >= edges.highest_row
    && feet <= edges.lowest_row
  in
  if ahead <= nearest || depth <= nearest || not in_picture then None
  else
    let w = px size.wide and h = px size.tall in
    Some { left = x -. (half *. w); top = feet -. h; w; h }

let horizon_row t = middle.y -. (focal *. tan (radians t.tilt))
