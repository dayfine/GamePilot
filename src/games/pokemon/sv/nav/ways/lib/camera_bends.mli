(** The camera's turns ("bends") within a walk's moves, and moves with a bend
    taken out again. The sticks sent last run on until new ones start, so a bend
    among the moves still to send may already have been made. GamePilot's own.
*)

type moves := Sv_rules.Walk_args.stick_move list

val turned : Sv_motion.Motion.t -> moves -> float
(** How far these moves turn the camera, degrees right. *)

val without : Sv_motion.Motion.t -> deg:float -> moves -> moves
(** The moves with the right stick let go over the first [deg] of their bends to
    that side, a tilt made with them gone too; the left stick runs the same. *)
