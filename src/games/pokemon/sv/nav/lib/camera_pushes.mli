(** What right-stick pushes laid within a run do to the walking camera, and the
    pushes that bring it round by so much. The sideways rate is
    {!Sv_rules.Camera_turn}'s; the up and down rate, which hangs on how far down
    the camera looks, was fitted on recorded hand drives. Turns are degrees,
    right positive; tilts degrees, down positive. GamePilot's own, from
    [dev/sv/camera_response.py] and [run_to_the_huts.py] of the walks steered
    from outside the program. *)

type span = { from_ms : float; until_ms : float }
(** A stretch of time, counted from the start of the moves it goes with. *)

val turned : Sv_rules.Walk_args.stick_move list -> span -> float
(** How far these moves, played one after the other, turn the camera in the
    span. A push too weak for the game to answer turns nothing. *)

val tilted : Sv_rules.Walk_args.stick_move list -> span -> tilt:float -> float
(** The same up and down, at the rate the camera has at [tilt]: right for the
    small tilts of a run, not for one that crosses the whole range. *)

type by = {
  turn : float;
  tilt : float;
  tilt_now : float;  (** how far down the camera looks before the tilt *)
}
(** What the camera is to do. *)

val while_running : by -> run_ms:float -> Sv_rules.Walk_args.stick_move list
(** Straight ahead for [run_ms], the left stick full up all the time, the camera
    pushed gently at first: both ways at once for as long as both last. A push
    of under 20 ms is left out. *)
