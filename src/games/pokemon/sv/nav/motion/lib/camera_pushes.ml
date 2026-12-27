module Args = Sv_rules.Walk_args

type camera_change = { turn : float; tilt : float; tilt_now : float }

let motion = Motion.on_foot

(* The weakest push the game surely counts in full: about 31 degrees a second to
   the side. *)
let push = 0.35
let least_push_ms = 20

let ahead right_stick hold_ms : Args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let while_running change ~run_ms =
  let turn_ms = Float.abs change.turn /. Motion.turn_rate motion push in
  let tilt_ms =
    Float.abs (change.tilt /. Motion.tilt_rate motion push ~tilt:change.tilt_now)
  in
  let x = Float.copy_sign push change.turn in
  let y = Float.copy_sign push (-.change.tilt) in
  let both = Float.min turn_ms tilt_ms in
  let whole ms = Float.to_int (Float.round ms) in
  let pushes =
    [
      ahead (x, y) (whole both);
      ahead (x, 0.) (whole (turn_ms -. both));
      ahead (0., y) (whole (tilt_ms -. both));
    ]
    |> List.filter (fun (m : Args.stick_move) -> m.hold_ms >= least_push_ms)
  in
  let pushed =
    List.fold_left (fun ms (m : Args.stick_move) -> ms + m.hold_ms) 0 pushes
  in
  let left = whole run_ms - pushed in
  if left > 0 then pushes @ [ ahead (0., 0.) left ] else pushes
