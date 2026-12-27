(** The right-stick pushes, laid within a run, that bring the walking camera
    round or up and down by so much, as a way to travel has it answer them.
    Turns are degrees, right positive; tilts degrees, down positive. GamePilot's
    own. *)

val tilt_while_running :
  Motion.t ->
  Sv_rules.Walk_args.stick_move list ->
  tilt:float ->
  tilt_now:float ->
  Sv_rules.Walk_args.stick_move list
(** The same moves, the camera tilted by about [tilt] in them: the gentle push
    of {!while_running}, laid where the player runs and the right stick is at
    rest, so that each turn stays as it is. What does not fit, or is shorter
    than 20 ms, is left out. For a few degrees: see {!camera_change}. *)

type camera_change = {
  turn : float;
  tilt : float;
  tilt_now : float;  (** how far down the camera looks before the tilt *)
}
(** What the camera is to do. The push is timed by how quick the camera tilts at
    [tilt_now], which changes on the way: a tilt of 3 degrees comes out right to
    a quarter of a degree, one of 10 is some degrees off. *)

val while_running :
  Motion.t ->
  camera_change ->
  run_ms:float ->
  Sv_rules.Walk_args.stick_move list
(** Straight ahead for [run_ms], or for as long as the pushes take when that is
    longer: the left stick full up all the time, the camera pushed gently at
    first, both ways at once for as long as both last. *)
