(** A plan's [walk_route] step: the route compiled from the area's waypoint map
    ({!Pokemon_waypoint.Route_compiler}), its last leg ending on the plan's
    [last_stop] when given, then walked leg by leg. New code, no fork
    counterpart. *)

val run :
  load_map:(string -> (Pokemon_waypoint.Waypoint_map.t, string) result) ->
  log:(string -> unit) ->
  Swsh_actions.Screen_walk.game_steps ->
  Swsh_rules.walk_route ->
  (unit, Engine_run.Failure.cause) result
(** Logs each compiled leg and walks them. Fails [route_map] for a map that does
    not load, [route_compile] or [route_empty] for a route that does not compile
    to legs, and [route_grass] for one through grass, which this walk does not
    clear. *)
