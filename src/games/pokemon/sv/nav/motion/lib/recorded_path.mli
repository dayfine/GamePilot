(** The line a walk is to run on open ground, and where a point stands against
    it; {!Motion.line} lays it from sticks. Places are seconds of running on the
    walk's plane: [x] along its heading 0, [y] to the right of that; headings
    are degrees from [x], positive right. GamePilot's own. *)

type point = float * float
(** [(x, y)]. *)

type t
(** The points it runs through, straight on past its last one. *)

val straight : length:float -> t
(** A straight path along [x], [length] long; with no end when infinite. *)

val of_points : ?heading:float -> point list -> t
(** The path through these points; along [heading], 0 when left out, past a
    single one. *)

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
