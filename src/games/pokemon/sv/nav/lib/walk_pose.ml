module Path = Recorded_path

type t = {
  x : float;
  y : float;
  camera : float;
  heading : float;
  path : Path.t;
}

let ms_per_s = 1000.
let half_turn = 180.
let radians d = d *. Float.pi /. half_turn

(* How far on along the line the way back heads. *)
let look_ahead = 3.

(* A stick this small does not move the player. *)
let still = 0.2

(* Cap lateral distance from the path so running against a blocked slope does
   not wind up unbounded off-line drift. *)
let max_off_line = 3.

let on_path ?at:(x, y = (0., 0.)) ?(turned = 0.) path =
  { x; y; camera = turned; heading = turned; path }

let at t = (t.x, t.y)
let heading t = t.heading
let camera t = t.camera
let path t = t.path
let place t = Path.place t.path (t.x, t.y)

let on_plane t ~ahead ~side =
  let c = cos (radians t.heading) and s = sin (radians t.heading) in
  (t.x +. (ahead *. c) -. (side *. s), t.y +. (ahead *. s) +. (side *. c))

let clamp_to_path path (x, y) =
  let pl = Path.place path (x, y) in
  if Float.abs pl.across <= max_off_line then (x, y)
  else
    let excess = pl.across -. Float.copy_sign max_off_line pl.across in
    let h = radians pl.heading in
    (x +. (excess *. sin h), y -. (excess *. cos h))

let moved ?(camera_turn = 0.) ?(stick = (0., 1.)) t ~dt_ms ~deg =
  let camera = t.camera +. camera_turn and sx, sy = stick in
  let tilt = Float.min 1. (Float.hypot sx sy) in
  let stick_deg = Float.atan2 sx sy *. half_turn /. Float.pi in
  if tilt < still then { t with camera; heading = t.heading +. camera_turn }
  else
    let a = radians (t.camera +. (camera_turn /. 2.) +. stick_deg +. deg)
    and s = tilt *. dt_ms /. ms_per_s in
    let x, y =
      clamp_to_path t.path (t.x +. (cos a *. s), t.y +. (sin a *. s))
    in
    { t with x; y; camera; heading = camera +. stick_deg }

let toward t p = Path.wrap (Path.bearing (t.x, t.y) p -. t.heading)

(* Pursuit: the point [look_ahead] past the walk's nearest on the line's nearest
   part, straight on (not round its next bend, a corner cut); never past the
   line's end, so a walk back from a detour near the end heads for the end
   point and does not run on past it (it aimed 1 s past: the overworld sim's
   herd-left scene ended 1.5-3 s past its corner). *)
let to_line t =
  let pl = place t in
  let ahead =
    if Path.ends t.path then
      Float.min look_ahead (Path.length t.path -. pl.along)
    else look_ahead
  in
  let h = radians pl.heading in
  toward t
    ( t.x +. (pl.across *. sin h) +. (ahead *. cos h),
      t.y -. (pl.across *. cos h) +. (ahead *. sin h) )

(* The camera may have turned more or less than the recording did. *)
let along_line t = Float.round (Path.wrap ((place t).heading -. t.heading))

let to_end t =
  if Path.ends t.path then toward t (Path.end_point t.path) else along_line t

let end_gap t =
  if Path.ends t.path then
    let ex, ey = Path.end_point t.path in
    Float.hypot (ex -. t.x) (ey -. t.y)
  else Float.abs (place t).across

let line_from_here t ~left =
  let along = Float.max 0. (Path.length t.path -. left) in
  let x, y = Path.point_at t.path along in
  { t with path = Path.shifted t.path (t.x -. x, t.y -. y) }
