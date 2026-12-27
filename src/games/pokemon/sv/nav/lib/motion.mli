(** Where sticks take the player and the camera on open ground, for one way to
    travel ({!t}). The left stick runs the player along the camera's heading;
    the right one alone turns and tilts the camera. Jumps, dashes and rocks are
    left out. Places are seconds of running, turns degrees, right positive,
    tilts degrees, down positive. GamePilot's own. *)

type stick := float * float
type moves := Sv_rules.Walk_args.stick_move list

type t
(** A way to travel: how the player and the camera answer the sticks. *)

val on_foot : t
(** Running as walks steered by read places count it: at one pace however far
    the stick is pushed, a moment after it moves. *)

val pose_after : t -> before:stick -> Goal_walk.pose -> moves -> Goal_walk.pose
(** The place at the moves' end, from the place at their start. [before] is the
    left stick up to then: its run still goes on for a moment. *)

type span = { from_ms : float; until_ms : float }
(** A stretch of time, counted from the start of the moves it goes with. *)

val turned : t -> moves -> span -> float
(** How far the moves turn the camera in the span. *)

val turn_rate : t -> float -> float
(** Degrees a ms for a right stick pushed so far to the side. *)

val tilt_rate : t -> float -> tilt:float -> float
(** Degrees a ms for one pushed so far up, while the camera looks down by
    [tilt]. *)
