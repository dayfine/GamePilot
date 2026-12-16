(** The way a walk's recorded sticks run on open ground, and where a walk stands
    against it: every held stick integrated, the left stick's run along the
    camera's heading and the right stick's turn of the camera at SV's rate
    ({!Sv_rules.camera_yaw}). GamePilot's own: with no collision the walk's
    place is known from its inputs alone, "it's just merging the vectors" (the
    user).

    Places are in seconds of running from where the walk started: [x] along the
    camera's first heading, [y] to its right. A heading is in degrees from [x],
    positive to the right. *)

type point = float * float
(** [(x, y)]. *)

type t
(** A recording's path: the points it runs through, straight on past its last
    one. *)

val straight : length:float -> t
(** A straight path along [x], [length] long; with no end when infinite. *)

val of_moves :
  ?yaw:Sv_rules.camera_yaw -> Sv_rules.Walk_args.stick_move list -> t
(** The path the moves run from the origin, the camera at heading 0, turning at
    [yaw] (default {!Sv_rules.camera_yaw}). *)

val of_points : point list -> t
(** The path through these points (heading 0 past a single one). *)

val ends : t -> bool
(** Whether the path has an end point (a recording) or runs on forever. *)

val end_point : t -> point
(** The path's last point. *)

val length : t -> float
(** The path's length to its last point. *)

type place = {
  along : float;  (** how far along the path the nearest point is *)
  across : float;  (** to the right of the path, negative left *)
  heading : float;  (** the path's heading there *)
}
(** Where a point stands against the path. *)

val place : t -> point -> place
(** The point's place against the path's nearest part (before its start and past
    its end, the path goes on straight). *)

val point_at : t -> float -> point
(** The path's point this far along it, straight on past either end. *)

val bearing : point -> point -> float
(** The heading from the first point to the second. *)

val wrap : float -> float
(** An angle in degrees brought into [(-180, 180]]. *)

val camera_turn :
  ?yaw:Sv_rules.camera_yaw ->
  Sv_rules.Walk_args.stick_move list ->
  from_ms:float ->
  to_ms:float ->
  float
(** Degrees the moves' right stick turns the camera between these times from
    their start, each move's first [dead_ms] turning nothing. *)
