(** How many times a waypoint walk ({!Map_walk}) can open the map, from its
    route alone. Only confirm waypoints plan map checks; the rest are fallbacks
    for a disagreeing minimap read, so the bound (counted in the .ml) is far
    above a good walk's, and the walk also stops at
    {!Map_check_budget.per_walk}. Ours: the fork never opens the map. *)

type t = {
  planned : int;
      (** The confirm waypoints' checks, the ones the plan asks for:
          {!Confirm_arrival.tries} each, one for an aim point's. *)
  clean : int;  (** The most with no restart. *)
  per_restart : int;  (** The most one restart adds. *)
  restarts : int;
      (** The most restarts: {!Map_walk.max_resumes} per waypoint. *)
}
(** A walk's map-check bound. *)

val checks_per_hold : int
(** The most map checks one hold's reads open: the read after it
    ({!Dead_reckoning.read_or_reckon}) and a sidestep's read again (3). *)

val route :
  Stick_walk.Move_physics.t ->
  ?start:Stick_walk.Map_leg.point ->
  ?aim:string list ->
  confirm:string list ->
  Stick_walk.Map_leg.waypoint list ->
  t
(** The bound of {!Map_walk.walk_route} on the same arguments ([aim]: the aim
    points' names). A confirm waypoint's distance runs from the waypoint before
    it, or [start]; a first one with no [start] has none. *)

val of_plan_route :
  by:Sv_rules.Walk_args.travel -> Sv_rules.Walk_args.route -> (t, string) result
(** {!route} of a plan walk's route ({!Plan_route}); [Error] for a travel with
    no map physics. *)

val worst : t -> int
(** [clean + restarts * per_restart]. *)
