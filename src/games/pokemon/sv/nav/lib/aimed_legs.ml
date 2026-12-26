module Route = Sv_rules.Goal_route
module Walk = Sv_rules.Walk_args

type limits = {
  frames : int;  (** the stick is aimed anew after so many of a push *)
  there : float;  (** a place this near is reached *)
  nearly : float;  (** so few degrees off, a leg on the run leads there *)
  aims : int;  (** at most to one place: it may lie inside the circle *)
}

let limits = { frames = 5; there = 0.3; nearly = 25.; aims = 60 }
let ms_per_s = 1000.

let hold ~off ~push hold_ms : Walk.stick_move =
  let x, y = Aimed_stick.toward off in
  { x; y; right_stick = (push, 0.); hold_ms; jump = false; dash = false }

(* The left stick is aimed for the middle of the time it is held. *)
let turning ~off ~at_most (turn : Walk_aim.turn) =
  let a_while = min turn.hold_ms (Walk_aim.ms_of_frames limits.frames) in
  let hold_ms = min at_most a_while in
  let part = float_of_int hold_ms /. float_of_int turn.hold_ms in
  hold ~off:(off -. (turn.degrees *. part /. 2.)) ~push:turn.push hold_ms

(* On from here with the stick aimed [off] degrees aside. *)
let aimed ~off ~far =
  let at_most = int_of_float (Float.round (far *. ms_per_s)) in
  match Walk_aim.turn off with
  | None -> hold ~off ~push:0. at_most
  | Some turn -> turning ~off ~at_most turn

type reached = {
  pose : Goal_walk.pose;
  before : float * float;
  moves : Walk.stick_move list;  (** the last first *)
}

let played reached moves =
  let left (m : Walk.stick_move) = (m.x, m.y) in
  {
    pose = Stick_motion.after ~before:reached.before reached.pose moves;
    before = List.fold_left (fun _ m -> left m) reached.before moves;
    moves = List.rev_append moves reached.moves;
  }

let rec to_place ~aims reached place =
  let { pose; before; _ } = reached in
  let far = Route.distance { x = pose.x; y = pose.y } place in
  if far < limits.there || aims = 0 then reached
  else
    let off = Walk_aim.off_course pose place in
    let leg =
      if Float.abs off > limits.nearly then None
      else Result.to_option (Walk_aim.through ~before pose [ place ])
    in
    match leg with
    | Some moves -> played reached moves
    | None ->
        to_place ~aims:(aims - 1) (played reached [ aimed ~off ~far ]) place

let through ~before pose places =
  let start = { pose; before; moves = [] } in
  let ended = List.fold_left (to_place ~aims:limits.aims) start places in
  List.rev ended.moves
