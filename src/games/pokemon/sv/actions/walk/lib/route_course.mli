(** A ride's route as a line of segments, as a steered ride rides it
    ({!Steered_route}): the previous point, then each waypoint's pin, each
    passed within its radius. Where a read lies along it, which points it has
    passed, the point some px ahead on it, and how far off it a read lies. *)

type t
(** The route: [prev] then the points; segment [k] runs to point [k]. *)

val make :
  physics:Stick_walk.Move_physics.t ->
  prev:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  t
(** The route from [prev] through the waypoints; each is passed within its stop
    radius, at least [physics]' [arrive_within]. *)

val points : t -> int
(** How many points the route has (its segments). *)

val nearest_segment : t -> Stick_walk.Map_leg.point -> int
(** The segment nearest the point. *)

val passed : t -> int -> Stick_walk.Map_leg.point -> int
(** [passed r k p]: the first point from [k] that [p] has not passed: one is
    passed within its radius, or once [p] is past it along its segment. *)

val ahead :
  t ->
  int ->
  Stick_walk.Map_leg.point ->
  ahead_px:float ->
  Stick_walk.Map_leg.point
(** [ahead r k p ~ahead_px]: the point [ahead_px] along the route from [p]'s
    foot on segment [k], at most the route's last point. *)

val length_px : t -> int -> Stick_walk.Map_leg.point -> float
(** The route's length from [p] by way of the points from [k]. *)

val off_route_px : t -> Stick_walk.Map_leg.point -> float
(** How far the point lies from the route's line: from its nearest segment. *)
