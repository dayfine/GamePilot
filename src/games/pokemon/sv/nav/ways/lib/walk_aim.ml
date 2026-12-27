module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route
module Motion = Sv_motion.Motion
module Goal_walk = Sv_motion.Goal_walk

let forward = (0., 1.)
let ms_per_s = 1000.
let frames_per_s = 30.
let frame_ms = ms_per_s /. frames_per_s
let half_turn = 180.

(* The weakest push the game surely counts in full: about 1 degree a frame. *)
let gentle = 0.35
let step_deg motion = Motion.turn_rate motion gentle *. frame_ms
let nearest value = Float.to_int (Float.round value)

(* A turn that can be made settles within five rounds; the rest is margin. *)
let most_rounds = 20

(* The most one turn may take, degrees. A turn carries the player sideways, so a
   place straight behind takes more than half a circle: 206 from 8 seconds of
   running away, 225 from 4.5. Nearer, the way there is mostly a loop. A place
   inside the circle of the turn passes any limit. *)
let most_turned = 225.
let most_frames motion = Float.to_int (most_turned /. step_deg motion)
let ms_of_frames frames = nearest (float_of_int frames *. frame_ms)

let run_on ~push hold_ms : Args.stick_move =
  let x, y = forward in
  { x; y; right_stick = (push, 0.); hold_ms; jump = false; dash = false }

(* A turn is its count of frames, right positive. *)
let frames_of motion deg = nearest (deg /. step_deg motion)

type turn = { push : float; hold_ms : int; degrees : float }

let turn_of motion frames =
  let push = Float.copy_sign gentle (float_of_int frames) in
  let hold_ms = ms_of_frames (abs frames) in
  let degrees = float_of_int frames *. step_deg motion in
  if frames = 0 then None else Some { push; hold_ms; degrees }

let turn motion off = turn_of motion (frames_of motion off)

let turn_moves motion frames =
  turn_of motion frames
  |> Option.map (fun { push; hold_ms; _ } -> run_on ~push hold_ms)
  |> Option.to_list

let straight seconds =
  match nearest (seconds *. ms_per_s /. frame_ms) with
  | 0 -> []
  | frames -> [ run_on ~push:0. (ms_of_frames frames) ]

let point (p : Goal_walk.pose) : Route.point = { x = p.x; y = p.y }

let off_course (from : Goal_walk.pose) place =
  Route.wrap (Route.bearing (point from) place -. from.heading)

(* The turn itself carries the player off the line it was reckoned from, so it
   is reckoned again from where it ends. Two neighbouring counts can each ask
   for the other, half a frame off: either will do. *)
let turn_to motion ~before from place =
  let run = Motion.pose_after motion ~before from in
  let rec settle ~rounds ~last frames =
    if abs frames > most_frames motion || rounds = 0 then None
    else
      let left = off_course (run (turn_moves motion frames)) place in
      let again =
        frames_of motion ((float_of_int frames *. step_deg motion) +. left)
      in
      if again = frames || (again = last && abs (again - frames) = 1) then
        Some (turn_moves motion frames)
      else settle ~rounds:(rounds - 1) ~last:frames again
  in
  let first = frames_of motion (off_course from place) in
  settle ~rounds:most_rounds ~last:first first

let leg motion ~before from place =
  let on_from turn =
    let turned = Motion.pose_after motion ~before from turn in
    let left = off_course turned place *. Float.pi /. half_turn in
    let far = Route.distance (point turned) place in
    turn @ straight (far *. Float.max 0. (cos left))
  in
  Option.map on_from (turn_to motion ~before from place)

let ( let* ) = Result.bind

(* The player runs on from one leg to the next. *)
let rec through motion ~before from = function
  | [] -> Ok []
  | place :: rest ->
      let leg = leg motion ~before from place in
      let* moves = Option.to_result ~none:place leg in
      let there = Motion.pose_after motion ~before from moves in
      let* others = through motion ~before:forward there rest in
      Ok (moves @ others)
