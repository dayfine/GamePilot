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

val on_foot_by_push : t
(** Running as walks by recorded sticks count it: at once, and at a pace in
    proportion to the push. *)

type run = {
  pace : float;  (** seconds of running a second; 0 for a stand *)
  aside : float;  (** its direction from the camera's *)
}
(** The run a left stick gives. *)

val run : t -> stick -> run
(** What the left stick does once the player answers it. *)

val pose_after : t -> before:stick -> Goal_walk.pose -> moves -> Goal_walk.pose
(** The place at the moves' end, from the place at their start. [before] is the
    left stick up to then: its run still goes on for a moment. *)

val along :
  t ->
  before:stick ->
  every_ms:int ->
  for_ms:int ->
  Goal_walk.pose ->
  moves ->
  Goal_walk.pose list
(** The places on the way, this one first, then one each [every_ms] (1 at
    least), up to [for_ms] or the moves' end. *)

val line : t -> before:stick -> Goal_walk.pose -> moves -> Recorded_path.t
(** The path run from this pose; [before] as in {!pose_after}. *)

type span = { from_ms : float; until_ms : float }
(** A stretch of time, counted from the start of the moves it goes with. *)

val turned : t -> moves -> span -> float
(** How far the moves turn the camera in the span. A push too weak for the game
    to answer is counted too. *)

val tilted : t -> moves -> span -> tilt:float -> float
(** How far they tilt it in the span, at whose start it looks down by [tilt]. A
    push too weak for the game to answer does not. *)

val turn_rate : t -> float -> float
(** Degrees a ms for a right stick pushed so far to the side. *)

val tilt_rate : t -> float -> tilt:float -> float
(** Degrees a ms for one pushed so far up, while the camera looks down by
    [tilt]. *)
