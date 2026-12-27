(** The legs of a run through places: one gentle turn of the camera toward each,
    then straight on, the player always running where the camera looks. Pushes
    last whole frames of the game, which turns the camera one step a frame.
    Distances are seconds of running. GamePilot's own. *)

val through :
  Sv_motion.Motion.t ->
  before:float * float ->
  Sv_motion.Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  (Sv_rules.Walk_args.stick_move list, Sv_rules.Goal_route.point) result
(** From this pose through every place, however sharp the first turn; [before]
    is the left stick up to then. [Error] with the first place that takes a turn
    of over 225 degrees, or lies inside the circle of the turn. *)

type turn = {
  push : float;  (** of the right stick, right positive *)
  hold_ms : int;  (** whole frames of the game *)
  degrees : float;  (** the camera's turn by then, right positive *)
}
(** One gentle turn of the camera. *)

val turn : Sv_motion.Motion.t -> float -> turn option
(** The turn nearest to so many degrees; [None] when that is no frame. *)

val ms_of_frames : int -> int
(** How long so many frames of the game are. *)

val off_course : Sv_motion.Goal_walk.pose -> Sv_rules.Goal_route.point -> float
(** How many degrees right of the camera's direction the place lies. *)
