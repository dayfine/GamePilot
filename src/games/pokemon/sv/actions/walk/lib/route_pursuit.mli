(** A route as one path for a steered ride ({!Steer_ride}): where a read lies on
    it, the points it has passed, and the point ahead to steer at. *)

type t
(** [prev], then the route's points; segment [k] runs to point [k]. *)

val lookahead_ms : int
(** How far ahead the steered point lies, in ms of travel (1500). *)

val make :
  physics:Stick_walk.Move_physics.t ->
  prev:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  t
(** The route from [prev] through the points, each passed within its stop radius
    or the physics' [arrive_within], whichever is wider. *)

val points : t -> int
(** The route's points ([prev] aside). *)

val nearest_segment : t -> Stick_walk.Map_leg.point -> int
(** The segment nearest the point: where a ride resumes. *)

val passed : t -> int -> Stick_walk.Map_leg.point -> int
(** From segment [k], the points behind a read: one within its radius, or one
    the read is past along its segment, is passed. *)

val pursuit :
  t ->
  physics:Stick_walk.Move_physics.t ->
  int ->
  Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.point
(** The point {!lookahead_ms} of travel along the route from the read's foot on
    segment [k]: what the camera steers at. *)

val length_px : t -> int -> Stick_walk.Map_leg.point -> float
(** The route's length from the point, by segment [k]'s point, to its end. *)
