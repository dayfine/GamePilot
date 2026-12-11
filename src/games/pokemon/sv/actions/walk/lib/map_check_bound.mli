(** How many times a waypoint walk ({!Map_walk}) can open the map, from its
    route alone. Ours: the fork's WorldNavigation never opens the map to read
    the player.

    Only the confirm waypoints ask for map checks; every other one is a fallback
    for a minimap read that disagrees, so the bound counts each place the code
    may open the map:
    - after each hold, up to {!checks_per_hold}: a far read that repeats
      ({!Walk_reads.read_near}), a read off the hold's dead-reckoned end
      ({!Walk_reads.check_reckoned}), and the read after a sidestep;
    - a leg's holds: its [corrections + 1] counted ones, each followed by up to
      {!Dead_reckoning.limit} holds capped from an estimate ({!Hold_cap}); into
      a confirm waypoint, also one capped hold ({!Confirm_arrival.hold_ms}) per
      distance it covers, assuming each moves the player (else {!Stall_watch}
      fails the leg);
    - each arrival: one check ({!Arrival_check}), or {!Confirm_arrival.tries} at
      a confirm waypoint;
    - a walk with no plan start: one for a far first read;
    - each restart (a wild battle, a call, an arrival read elsewhere): one after
      the battle, a leg back to the line ({!Leg_line}) and the waypoint's leg
      again, at most {!Map_walk.max_resumes} per waypoint.

    The bound is far above what a walk takes when its reads are good (none, or
    the confirm checks): it shows what the code allows, which is why the walk
    also stops at {!Map_check_budget.per_walk}. *)

type t = {
  planned : int;
      (** The confirm waypoints' checks, {!Confirm_arrival.tries} each: the ones
          the plan asks for. *)
  clean : int;  (** The most with no restart. *)
  per_restart : int;  (** The most one restart adds. *)
  restarts : int;
      (** The most restarts: {!Map_walk.max_resumes} per waypoint. *)
}
(** A walk's map-check bound. *)

val checks_per_hold : int
(** Map checks after one hold, at most (3). *)

val route :
  Stick_walk.Move_physics.t ->
  ?start:Stick_walk.Map_leg.point ->
  confirm:string list ->
  Stick_walk.Map_leg.waypoint list ->
  t
(** [route physics ?start ~confirm waypoints]: the bound of
    {!Map_walk.walk_route} on the same arguments. A confirm waypoint's distance
    runs from the waypoint before it, or [start]; a first one with no [start]
    has none. *)

val of_plan_route :
  by:Sv_rules.Walk_args.travel -> Sv_rules.Walk_args.route -> (t, string) result
(** {!route} of a plan walk's route ({!Plan_route}); [Error] for a travel with
    no map physics. *)

val worst : t -> int
(** [clean + restarts * per_restart]. *)
