module Path = Sv_motion.Recorded_path

type pokemon = Overworld_camera.pokemon = { ahead : float; side : float }
type t = { pose : Sv_motion.Walk_pose.t; held : float }

let on_path ?from path =
  { pose = Sv_motion.Walk_pose.on_path ?from path; held = 0. }

let start ~length = on_path (Path.straight ~length)
let on_line = start ~length:Float.infinity
let pose t = t.pose
let held t = t.held
let off_line t = (Sv_motion.Walk_pose.place t.pose).across
let on_plane t p = Sv_motion.Walk_pose.on_plane t.pose (p.ahead, p.side)

type turns = { step_deg : float; max_steps : int }

let turns = { step_deg = 5.; max_steps = 9 }
let clamp ~most v = Float.max (-.most) (Float.min most v)
let max_turn = turns.step_deg *. float_of_int turns.max_steps
let in_steps deg = turns.step_deg *. Float.round (deg /. turns.step_deg)
let to_line t = clamp ~most:max_turn (Sv_motion.Walk_pose.to_line t.pose)
let along_line t = Sv_motion.Walk_pose.along_line t.pose
let to_end t = in_steps (Sv_motion.Walk_pose.to_end t.pose)
let end_gap t = Sv_motion.Walk_pose.end_gap t.pose
let to_end_ms t = Units.Time_duration.(in_ms (of_seconds (end_gap t)))

(* Whole steps off the line's heading, one at least: the last of the way back
   is not rounded away. *)
let back_to_line t =
  let along = along_line t in
  let back = to_line t -. along in
  let steps = Float.round (back /. turns.step_deg) in
  along
  +. (turns.step_deg *. if steps = 0. then Float.copy_sign 1. back else steps)

(* On the line the turn held is kept while it runs within [hold_slack] degrees
   of the line: each new turn is a new batch. *)
let hold_slack = 3.

let hold_line t =
  let along = along_line t in
  if Float.abs (along -. t.held) <= hold_slack then t.held else along

(* On its line within this. *)
let on_line_within = 0.05

let turn t =
  if Float.abs (off_line t) <= on_line_within then hold_line t
  else back_to_line t

(* A detour still uses up some of the recording, so that a walk turned across
   or back along its line for long ends by its clock. *)
let least_progress = 0.4

let progress ~deg ~ms =
  ms *. Float.max least_progress (cos (Overworld_camera.radians deg))

let laid t path = { t with pose = Sv_motion.Walk_pose.laid t.pose path }

let onto t ~stick path =
  { t with pose = Sv_motion.Walk_pose.onto t.pose ~stick path }

let now_at ?stick t place ~deg =
  { pose = Sv_motion.Walk_pose.now_at ?stick t.pose place; held = deg }

let moved ?camera_turn ?stick t ~dt_ms ~deg =
  {
    pose = Sv_motion.Walk_pose.moved ?camera_turn ?stick t.pose ~dt_ms ~deg;
    held = deg;
  }

let origin = (0., 0.)

let along ~stick:(x, y) p =
  let heading = Sv_motion.Recorded_path.bearing origin (y, x) in
  let ahead, side =
    Sv_motion.Plane_frame.seen_from { at = origin; heading } (p.ahead, p.side)
  in
  { ahead; side }

let turned deg (x, y) =
  let y, x =
    Sv_motion.Plane_frame.placed { at = origin; heading = deg } (y, x)
  in
  (x, y)
