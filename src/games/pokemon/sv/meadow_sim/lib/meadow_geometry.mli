(** Plane geometry of the meadow simulator: points in seconds of running (x
    east, y out of Station 1's door), headings in degrees clockwise from y. *)

type vec = { x : float; y : float }
(** A point or a step on the plane. *)

val half_turn : float
(** 180 degrees. *)

val radians : float -> float
(** Degrees to radians. *)

val degrees : float -> float
(** Radians to degrees. *)

val dir : float -> vec
(** The unit step along a heading. *)

val add : vec -> vec -> vec
(** Sum. *)

val sub : vec -> vec -> vec
(** Difference. *)

val scale : float -> vec -> vec
(** Multiple. *)

val dot : vec -> vec -> float
(** Dot product. *)

val norm : vec -> float
(** Length. *)

val heading_of : vec -> float
(** The heading a step points along. *)

val distance : vec -> vec -> float
(** Between two points. *)

val right_of : float -> float
(** The heading a quarter turn right. *)

val crosses_line : vec -> vec -> vec list -> bool
(** Whether a step crosses a polyline. *)

val inside : vec -> vec list -> bool
(** Whether a point lies in a closed ring (first point repeated last). *)
