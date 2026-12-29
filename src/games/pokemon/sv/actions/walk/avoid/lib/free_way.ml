module Path = Sv_motion.Recorded_path
module Pose = Sv_motion.Walk_pose

type room = { left : float; right : float }

(* A Pokémon on the line is passed 0.7 off it, 0.1 more than the clearance a
   dodge keeps. *)
let narrow = 0.7

type measured = { left_room : float option; right_room : float option }

let not_measured = { left_room = None; right_room = None }

let within measured (beside : Sv_rules.Route_legs.beside) =
  let side neighbour room =
    if Sv_rules.Route_legs.can_fall neighbour then Some 0. else room
  in
  {
    left_room = side beside.left measured.left_room;
    right_room = side beside.right measured.right_room;
  }

type look = { left_blocked : bool; right_blocked : bool }

(* What is left beside the walk where the ground looks blocked. *)
let beside_blocked = 0.1

(* The player's own half width, kept off what ends the room: its middle this
   near a rock is held by it. *)
let body = 0.1

let seen_room measured look =
  let side blocked = function
    | Some room -> Float.max 0. (room -. body)
    | None -> if blocked then beside_blocked else narrow
  in
  {
    left = side look.left_blocked measured.left_room;
    right = side look.right_blocked measured.right_room;
  }

type t = { pose : Pose.t; room : room }

let radians = Overworld_camera.radians

let off_heading t deg =
  Path.wrap (Pose.heading t.pose +. deg -. (Pose.place t.pose).heading)

(* How fast the way turned so leaves the line, to the right. *)
let drift t deg = sin (radians (off_heading t deg))

(* The room from there to the side it drifts to; below 0 past it. *)
let left_over t ~drift ~across =
  if drift > 0. then t.room.right -. across else t.room.left +. across

(* When the way has used up its side's room: at once when it is past it. *)
let used_up_from t ~across deg =
  let drift = drift t deg in
  if drift = 0. then Float.infinity
  else Float.max 0. (left_over t ~drift ~across /. Float.abs drift)

let used_up t deg = used_up_from t ~across:(Pose.place t.pose).across deg

(* Past its room a walk runs this much back toward its line: beside the line a
   heading a few degrees out, too little for a new turn, goes on drifting. *)
let back_in_deg = 10.

(* Only from past the edge the way drifts to: one that crosses the line from
   past the other edge comes to its own from inside. *)
let back_in t deg =
  let drift = drift t deg in
  if left_over t ~drift ~across:(Pose.place t.pose).across >= 0. then 0.
  else -.Float.copy_sign back_in_deg drift

let along_edge t deg =
  let along = Path.wrap (Pose.along_line t.pose +. back_in t deg) in
  if used_up t deg = Float.infinity then deg else along

let turn t deg ~after = if after < used_up t deg then deg else along_edge t deg

(* So far inside its room a walk is clearly back: nearer the edge the turn along
   the line would end and begin again from one look to the next. *)
let still_edge = 0.2

let at_edge t deg ~after ~was =
  let across = (Pose.place t.pose).across and drift = drift t deg in
  after >= used_up t deg
  || (was && drift <> 0. && left_over t ~drift ~across < still_edge)

let on_plane t (along, across) =
  let path = Pose.path t.pose in
  let at = Path.point_at path ((Pose.place t.pose).along +. along) in
  let { Path.heading; _ } = Path.place path at in
  Sv_motion.Plane_frame.placed { at; heading } (0., across)

let beside_line t (from, across) deg ~after =
  let off = radians (off_heading t deg) in
  let turned = Float.min after (used_up_from t ~across deg) in
  let along = (turned *. cos off) +. (after -. turned) in
  (from +. along, across +. (turned *. sin off))

let place t deg ~after =
  beside_line t (0., (Pose.place t.pose).across) deg ~after |> on_plane t
