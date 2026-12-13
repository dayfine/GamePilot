(** A plan walk's route ({!Sv_rules.Walk_args}) as {!Map_walk} walks it: its
    travel, points, waypoints and confirm waypoints. *)

val of_travel : Sv_rules.Walk_args.travel -> Stick_walk.Move_method.t
(** A plan walk's [by]: on foot walks, a ride rides, a dash dashes. *)

val of_point : Sv_rules.Walk_args.point -> Stick_walk.Map_leg.point
(** A plan walk's map point. *)

val of_waypoint : Sv_rules.Walk_args.waypoint -> Stick_walk.Map_leg.waypoint
(** A plan walk's waypoint, for {!Map_walk.walk_route}. *)

val confirm_names : Sv_rules.Walk_args.waypoint list -> string list
(** The names of a plan walk's confirm waypoints, for {!Map_walk.walk_route}. *)

val steady_names : Sv_rules.Walk_args.waypoint list -> string list
(** The names of a plan walk's steady waypoints, for {!Steered_route}. *)

val aim_names : Sv_rules.Walk_args.waypoint list -> string list
(** The names of a plan walk's aim waypoints, for {!Steered_route.walk_route}.
*)

val walk :
  ?start:Sv_rules.Walk_args.point ->
  ?start_unread:bool ->
  ?ride_speed:float ->
  ?rider:Steer_ride.rider ->
  ?steady:Steady_ride.game_steps ->
  Map_walk.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  Sv_rules.Walk_args.waypoint list ->
  (unit, Engine_run.Failure.cause) result
(** {!Map_walk.walk_route} on a plan walk's route (steered by [rider],
    {!Steered_route}, when given, its steady waypoints ridden by [steady]), at
    most {!Map_check_budget.per_walk} map checks, their count logged.
    [start_unread]: the start as given; [ride_speed]: the rider's own speed. *)
