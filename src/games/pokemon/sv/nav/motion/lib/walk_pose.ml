module Path = Recorded_path

type t = {
  player : Plane_frame.t;
  heading : float;
  restarted : float;
  path : Path.t;
}

let ms_per_s = 1000.
let half_turn = 180.
let radians d = d *. Float.pi /. half_turn

(* How far on along the line the way back heads. *)
let look_ahead = 3.

(* Cap lateral distance from the path so running against a blocked slope does
   not wind up unbounded off-line drift. *)
let max_off_line = 3.
let origin : Goal_walk.pose = { x = 0.; y = 0.; heading = 0. }

let on_path ?(from = origin) path =
  let player = Plane_frame.of_pose from in
  { player; heading = player.heading; restarted = 0.; path }

let player t = t.player
let at t = t.player.at
let heading t = t.heading
let camera t = t.player.heading
let path t = t.path
let restarted t = t.restarted
let place t = Path.place t.path (at t)
let on_plane t = Plane_frame.placed { t.player with heading = t.heading }

(* Where this stick runs with the camera there; none for one that rests. *)
let way_of ~camera stick =
  let run = Motion.run Motion.on_foot_by_push stick in
  if run.pace = 0. then None else Some (camera +. run.aside)

let now_at ?(stick = (0., 0.)) t pose =
  let player = Plane_frame.of_pose pose in
  let turned = Path.wrap (player.heading -. camera t) in
  let heading =
    way_of ~camera:player.heading stick
    |> Option.value ~default:(t.heading +. turned)
  in
  { t with player; heading }

let laid t path = { t with path }

let onto t ~stick path =
  let heading =
    Option.value (way_of ~camera:(camera t) stick) ~default:t.heading
  in
  let restarted = t.restarted +. Path.wrap (heading -. t.heading) in
  { t with heading; restarted; path }

let clamp_to_path path (x, y) =
  let pl = Path.place path (x, y) in
  if Float.abs pl.across <= max_off_line then (x, y)
  else
    let excess = pl.across -. Float.copy_sign max_off_line pl.across in
    let h = radians pl.heading in
    (x +. (excess *. sin h), y -. (excess *. cos h))

let moved ?(camera_turn = 0.) ?(stick = (0., 1.)) t ~dt_ms ~deg =
  let before = camera t and x, y = at t in
  let camera = before +. camera_turn in
  let { Motion.pace; aside } = Motion.(run on_foot_by_push) stick in
  if pace = 0. then
    let player = { t.player with heading = camera } in
    { t with player; heading = t.heading +. camera_turn }
  else
    let a = radians (before +. (camera_turn /. 2.) +. aside +. deg)
    and s = pace *. dt_ms /. ms_per_s in
    let at = clamp_to_path t.path (x +. (cos a *. s), y +. (sin a *. s)) in
    { t with player = { at; heading = camera }; heading = camera +. aside }

let toward t p = Path.wrap (Path.bearing (at t) p -. t.heading)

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
  toward t
    (Plane_frame.placed
       { at = at t; heading = pl.heading }
       (ahead, -.pl.across))

(* The camera may have turned more or less than the recording did. *)
let along_line t = Float.round (Path.wrap ((place t).heading -. t.heading))

let to_end t =
  if Path.ends t.path then toward t (Path.end_point t.path) else along_line t

let end_gap t =
  if Path.ends t.path then
    let ex, ey = Path.end_point t.path and x, y = at t in
    Float.hypot (ex -. x) (ey -. y)
  else Float.abs (place t).across
