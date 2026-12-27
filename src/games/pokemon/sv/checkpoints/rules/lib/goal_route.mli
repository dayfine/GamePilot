(** Places on an area's plane, which is measured in seconds of running from a
    start: x to the right and y along the heading there, headings in degrees
    clockwise from y. *)

type pose = { x : float; y : float; heading : float }
(** A place on the plane and the camera's heading there. *)

type point = { x : float; y : float }
(** A point on the plane, in seconds of running. *)

(** What a hazard of the plane is. *)
type hazard_kind =
  | Rock  (** an area the walk slides along: its outline, closed *)
  | Drop  (** a line fallen over: a rim *)
  | Wall  (** a line slid along *)

type hazard = { id : string; kind : hazard_kind; points : point list }
(** A hazard drawn on the plane: a polyline, or a rock's outline. *)

val distance : point -> point -> float
(** Seconds of running between two points. *)

val bearing : point -> point -> float
(** The heading from the first point to the second, degrees clockwise from y. *)

val further : point -> heading:float -> by:float -> point
(** The point so many seconds of running from this one at this heading; behind
    it when [by] is negative. *)

val wrap : float -> float
(** An angle brought into (-180, 180\]. *)
