(** The routes a run's plans name (a walk's ["route": "<name>"]), read before
    the run: [routes/<name>.json], and the ground a route by places names,
    [grounds/<name>.json]. GamePilot's own. *)

(** What leads a walk along a route. *)
type route =
  | By_places of Sv_rules.Goal_route.t
      (** Places on the ground, read in maps. *)
  | By_legs of Sv_rules.Route_legs.t
      (** What each leg says, told by the pictures. It needs no maps. *)

val decode :
  ground:(string -> (Sv_plan_format.Goal_route_decode.ground, string) result) ->
  where:string ->
  Yojson.Safe.t ->
  (route, string) result
(** A route file: by legs if it has [legs]
    ({!Sv_plan_format.Route_legs_decode}), else by places
    ({!Sv_plan_format.Goal_route_decode}). *)

val on_these_maps : maps:string list -> route -> (route, string) result
(** The route again, if it can be walked with these sets of maps held. *)

val read :
  maps:string list ->
  Sv_engine.Plan.t list ->
  ((string * route) list, string) result
(** Each route once, by its name; none for plans with no such walk. [maps] are
    the ids of the sets held ({!Sv_walk_live.Point_map_files.t}). An error names
    the plan's event and what is wrong: a file missing or unreadable, or for a
    route by places no maps held, or its set not among them. *)

val by_places : (string * route) list -> (string * Sv_rules.Goal_route.t) list
(** Those of them that are by places. *)

val by_legs : (string * route) list -> (string * Sv_rules.Route_legs.t) list
(** Those of them that are by legs. *)

val sets :
  (string * route) list ->
  Sv_engine.Plan.t list ->
  ((string * string) list, string) result
(** The id of each checkpoint that walks by the places of one of these routes,
    with the id of the maps they are drawn on. [Error] when one checkpoint's
    routes are drawn on different sets. *)
