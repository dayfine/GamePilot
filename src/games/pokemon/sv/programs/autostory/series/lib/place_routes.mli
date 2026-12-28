(** The routes a run's plans name (a walk's ["route": "<name>"]), read before
    the run ({!Sv_plan_format.Goal_route_decode}): [routes/<name>.json], and the
    ground it names, [grounds/<name>.json]. GamePilot's own. *)

val read :
  maps:string option ->
  Sv_engine.Plan.t list ->
  ((string * Sv_rules.Goal_route.t) list, string) result
(** Each route once, by its name; none for plans with no such walk. [maps] is
    the id of the set held ({!Sv_walk_live.Point_map_files.t}). An error names
    the plan's event and what is wrong: a file missing or unreadable, no maps
    held, or another set than the route's. *)
