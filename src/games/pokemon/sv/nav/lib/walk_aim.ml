module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

type limits = { turn : float; passed : float }

let limits = { turn = 20.; passed = 1.0 }

type t = Sticks of Args.stick_move list | Too_sharp of float | Nearly_there

let forward = (0., 1.)
let ms_per_s = 1000.
let frames_per_s = 30.
let frame_ms = ms_per_s /. frames_per_s
let half_turn = 180.

(* The weakest push the game surely counts in full: about 1 degree a frame. *)
let gentle = 0.35
let step_deg = gentle *. Sv_rules.Camera_turn.deg_per_ms *. frame_ms

(* A turn corrected for its own way settles in two or three rounds. *)
let most_rounds = 20
let nearest value = Float.to_int (Float.round value)

let hold ~frames push : Args.stick_move list =
  if frames = 0 then []
  else
    let x, y = forward in
    let hold_ms = nearest (float_of_int frames *. frame_ms) in
    [ { x; y; right_stick = (push, 0.); hold_ms; jump = false; dash = false } ]

(* A turn is its count of frames, right positive. *)
let frames_of deg = nearest (deg /. step_deg)

let turn_moves frames =
  hold ~frames:(abs frames) (Float.copy_sign gentle (float_of_int frames))

let straight seconds =
  hold ~frames:(nearest (seconds *. ms_per_s /. frame_ms)) 0.

let run = Stick_motion.after ~before:forward
let point (p : Goal_walk.pose) : Route.point = { x = p.x; y = p.y }

let off_course (from : Goal_walk.pose) place =
  Route.wrap (Route.bearing (point from) place -. from.heading)

(* The turn itself carries the player off the line it was reckoned from, so it
   is reckoned again from where it ends. *)
let leg from place =
  let rec settle rounds frames =
    let turned = run from (turn_moves frames) in
    let left = off_course turned place in
    let again = frames_of ((float_of_int frames *. step_deg) +. left) in
    if again <> frames && rounds > 0 then settle (rounds - 1) again
    else
      let far = Route.distance (point turned) place in
      let ahead = far *. Float.max 0. (cos (left *. Float.pi /. half_turn)) in
      turn_moves frames @ straight ahead
  in
  settle most_rounds (frames_of (off_course from place))

let legs from places =
  let add (from, moves) place =
    let next = leg from place in
    (run from next, List.rev_append next moves)
  in
  List.rev (snd (List.fold_left add (from, []) places))

let rec still_ahead from = function
  | place :: rest when Route.distance (point from) place < limits.passed ->
      still_ahead from rest
  | places -> places

let aim from path =
  match still_ahead from path with
  | [] -> Nearly_there
  | next :: _ as places ->
      let off = off_course from next in
      if Float.abs off > limits.turn then Too_sharp off
      else Sticks (legs from places)
