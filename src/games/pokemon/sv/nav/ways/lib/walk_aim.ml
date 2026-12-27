module Args = Sv_rules.Walk_args
module Route = Sv_rules.Goal_route

type limits = { turn : float; passed : float }

let limits = { turn = 20.; passed = 1.0 }

type purpose = Correcting of { corner : float } | Setting_off

type t =
  | Sticks of Args.stick_move list
  | Too_sharp of float
  | Out_of_reach of Route.point
  | Nearly_there

let motion = Sv_motion.Motion.on_foot
let forward = (0., 1.)
let ms_per_s = 1000.
let frames_per_s = 30.
let frame_ms = ms_per_s /. frames_per_s
let half_turn = 180.

(* The weakest push the game surely counts in full: about 1 degree a frame. *)
let gentle = 0.35
let step_deg = Sv_motion.Motion.turn_rate motion gentle *. frame_ms
let nearest value = Float.to_int (Float.round value)

(* A turn that can be made settles within five rounds; the rest is margin. *)
let most_rounds = 20

(* The most one turn may take, degrees. A turn carries the player sideways, so a
   place straight behind takes more than half a circle: 206 from 8 seconds of
   running away, 225 from 4.5. Nearer, the way there is mostly a loop. A place
   inside the circle of the turn passes any limit. *)
let most_turned = 225.
let most_frames = Float.to_int (most_turned /. step_deg)
let ms_of_frames frames = nearest (float_of_int frames *. frame_ms)

let run_on ~push hold_ms : Args.stick_move =
  let x, y = forward in
  { x; y; right_stick = (push, 0.); hold_ms; jump = false; dash = false }

(* A turn is its count of frames, right positive. *)
let frames_of deg = nearest (deg /. step_deg)

type turn = { push : float; hold_ms : int; degrees : float }

let turn_of frames =
  let push = Float.copy_sign gentle (float_of_int frames) in
  let hold_ms = ms_of_frames (abs frames) in
  let degrees = float_of_int frames *. step_deg in
  if frames = 0 then None else Some { push; hold_ms; degrees }

let turn off = turn_of (frames_of off)

let turn_moves frames =
  turn_of frames
  |> Option.map (fun { push; hold_ms; _ } -> run_on ~push hold_ms)
  |> Option.to_list

let straight seconds =
  match nearest (seconds *. ms_per_s /. frame_ms) with
  | 0 -> []
  | frames -> [ run_on ~push:0. (ms_of_frames frames) ]

let running = Sv_motion.Motion.pose_after motion ~before:forward
let standing = Sv_motion.Motion.pose_after motion ~before:(0., 0.)
let point (p : Sv_motion.Goal_walk.pose) : Route.point = { x = p.x; y = p.y }

let off_course (from : Sv_motion.Goal_walk.pose) place =
  Route.wrap (Route.bearing (point from) place -. from.heading)

(* [run] is [running] or [standing], as the player is when the leg starts.

   The turn itself carries the player off the line it was reckoned from, so it
   is reckoned again from where it ends. Two neighbouring counts can each ask
   for the other, half a frame off: either will do. *)
let turn_to run from place =
  let rec settle ~rounds ~before frames =
    if abs frames > most_frames || rounds = 0 then None
    else
      let left = off_course (run from (turn_moves frames)) place in
      let again = frames_of ((float_of_int frames *. step_deg) +. left) in
      if again = frames || (again = before && abs (again - frames) = 1) then
        Some (turn_moves frames)
      else settle ~rounds:(rounds - 1) ~before:frames again
  in
  let first = frames_of (off_course from place) in
  settle ~rounds:most_rounds ~before:first first

let leg run from place =
  let on_from turn =
    let turned = run from turn in
    let left = off_course turned place *. Float.pi /. half_turn in
    let far = Route.distance (point turned) place in
    turn @ straight (far *. Float.max 0. (cos left))
  in
  Option.map on_from (turn_to run from place)

let rec legs run from = function
  | [] -> Ok []
  | place :: rest -> (
      match leg run from place with
      | None -> Error place
      | Some moves ->
          Result.map (List.append moves) (legs running (run from moves) rest))

let through ~before = legs (Sv_motion.Motion.pose_after motion ~before)

let rec still_ahead from = function
  | place :: rest when Route.distance (point from) place < limits.passed ->
      still_ahead from rest
  | places -> places

(* What a turn of [off] takes beyond the path's own: nothing while it goes toward
   the corner's side and no further, as part of it may be behind the player. *)
let beyond ~corner off =
  let least = Float.min 0. corner and most = Float.max 0. corner in
  off -. Float.min most (Float.max least off)

let too_sharp purpose off =
  match purpose with
  | Correcting { corner } -> Float.abs (beyond ~corner off) > limits.turn
  | Setting_off -> false

let run_from = function Correcting _ -> running | Setting_off -> standing

let aim purpose from path =
  match still_ahead from path with
  | [] -> Nearly_there
  | next :: _ as places -> (
      let off = off_course from next in
      if too_sharp purpose off then Too_sharp off
      else
        match legs (run_from purpose) from places with
        | Ok moves -> Sticks moves
        | Error place -> Out_of_reach place)
