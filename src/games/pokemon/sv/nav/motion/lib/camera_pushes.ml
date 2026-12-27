module Args = Sv_rules.Walk_args

type camera_change = { turn : float; tilt : float; tilt_now : float }

(* The weakest push the game surely counts in full: about 31 degrees a second to
   the side. *)
let push = 0.35
let least_push_ms = 20

let ahead right_stick hold_ms : Args.stick_move =
  { x = 0.; y = 1.; right_stick; hold_ms; jump = false; dash = false }

let tilt_ms motion ~tilt ~tilt_now =
  Float.abs (tilt /. Motion.tilt_rate motion push ~tilt:tilt_now)

let whole ms = Float.to_int (Float.round ms)
let runs motion (m : Args.stick_move) = (Motion.run motion (m.x, m.y)).pace > 0.

let rec push_over motion y ms : Args.stick_move list -> Args.stick_move list =
  function
  | m :: rest
    when min ms m.hold_ms >= least_push_ms
         && m.right_stick = (0., 0.)
         && runs motion m ->
      let hold_ms = min ms m.hold_ms in
      let pushed = { m with right_stick = (0., y); hold_ms } in
      let after = { m with hold_ms = m.hold_ms - hold_ms } in
      let rest = push_over motion y (ms - hold_ms) rest in
      if after.hold_ms > 0 then pushed :: after :: rest else pushed :: rest
  | m :: rest -> m :: push_over motion y ms rest
  | [] -> []

let tilt_while_running motion moves ~tilt ~tilt_now =
  let ms = whole (tilt_ms motion ~tilt ~tilt_now) in
  push_over motion (Float.copy_sign push (-.tilt)) ms moves

let while_running motion change ~run_ms =
  let turn_ms = Float.abs change.turn /. Motion.turn_rate motion push in
  let tilt_ms = tilt_ms motion ~tilt:change.tilt ~tilt_now:change.tilt_now in
  let x = Float.copy_sign push change.turn in
  let y = Float.copy_sign push (-.change.tilt) in
  let both = Float.min turn_ms tilt_ms in
  let pushes =
    [
      ahead (x, y) (whole both);
      ahead (x, 0.) (whole (turn_ms -. both));
      ahead (0., y) (whole (tilt_ms -. both));
    ]
    |> List.filter (fun (m : Args.stick_move) -> m.hold_ms >= least_push_ms)
  in
  let left = whole run_ms - Stick_moves.total_ms pushes in
  if left > 0 then pushes @ [ ahead (0., 0.) left ] else pushes
