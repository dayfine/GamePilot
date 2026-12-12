(** A ride's route ({!Map_walk}'s waypoints) in one steered hold
    ({!Steer_ride}): its points are passed, never stopped at. The ride stops
    only at the last point or a confirm point (settled as {!Map_walk} does), for
    a talk or battle, or when its reads are lost (then the held walk takes the
    next point). After a wild battle it resumes from the nearest segment. A
    stretch of [steady] points is ridden in short slow holds instead
    ({!Steady_ride}). An [aim] point is reached in one straight hold from the
    last known position, with no corrections; a confirm on it reads where the
    ride got to and the route goes on from that read. *)

val walk_route :
  ?start:Stick_walk.Map_leg.point ->
  ?start_unread:bool ->
  ?ride_speed:float ->
  ?confirm:string list ->
  ?aim:string list ->
  ?steady:Steady_ride.points ->
  Map_walk.game_steps ->
  Steer_ride.rider ->
  name:string ->
  by:Stick_walk.Move_method.t ->
  Stick_walk.Map_leg.waypoint list ->
  (unit, Engine_run.Failure.cause) result
(** {!Map_walk.walk_route}'s walk, steered by the rider; [ride_speed], when
    given, in place of the ride's usual speed. *)
