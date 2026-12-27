(** The right-stick pushes that bring the camera round by so much while the
    player runs, at {!Motion.on_foot}'s rates. Turns are degrees, right
    positive; tilts degrees, down positive. GamePilot's own. *)

type camera_change = {
  turn : float;
  tilt : float;
  tilt_now : float;  (** how far down the camera looks before the tilt *)
}
(** What the camera is to do. *)

val while_running :
  camera_change -> run_ms:float -> Sv_rules.Walk_args.stick_move list
(** Straight ahead for [run_ms], or for as long as the pushes take when that is
    longer: the left stick full up all the time, the camera pushed gently at
    first, both ways at once for as long as both last. *)
