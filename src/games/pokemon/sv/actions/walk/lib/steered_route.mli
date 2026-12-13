(** A ride's route ({!Map_walk}'s waypoints) in one steered hold
    ({!Steer_ride}): its points are passed, never stopped at. The ride stops
    only at the last point or a confirm point (settled as {!Map_walk} does), for
    a talk or battle, or when its reads are lost (then the held walk takes the
    next point). After a wild battle it resumes from the nearest segment. An
    [aim] point is one straight hold ({!Aim_leg}); a confirm on it reads where
    the ride got to and aims again until within its radius. A stretch of
    [steady] points is ridden in short slow holds ({!Steady_ride}). *)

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
(** {!Map_walk.walk_route}'s walk, steered by the rider; [ride_speed] (minimap
    px per second), when given, is the speed of its steered runs, held walks and
    aim holds, in place of the travel's usual one. A run that dashes keeps
    {!Map_walk.dash_physics}. *)
