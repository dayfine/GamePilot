(** The routes a run's plans walk by the places maps show (["way_from"]), read
    before the run: [routes/<name>/places.json] ({!Sv_walk.Place_route_file}).
    GamePilot's own. *)

val read :
  maps:bool ->
  Sv_engine.Plan.t list ->
  ((string * Sv_walk.Place_way.route) list, string) result
(** Each route once, by its name; none for plans with no such walk. An error
    names the plan's event and the file that is missing or does not read, or,
    with no [maps] held, the variable that names their folder. *)
