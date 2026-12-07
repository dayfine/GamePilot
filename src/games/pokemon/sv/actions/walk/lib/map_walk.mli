(** Closed-loop waypoint walking for Scarlet and Violet overworld routes
    (docs/design/Waypoint-Movement.md). Uses {!Stick_walk.Map_leg} to plan each
    leg from minimap position reads ({!Sv_readers.Minimap_position}), turns the
    camera through {!Camera_turn.face}, and holds the left stick forward for the
    planned duration. *)

val walk_physics : Stick_walk.Move_physics.t
(** Measured on console A (Scarlet, 2026-12-01, 10 legs of 2000 ms back and
    forth on Poco Path): median 7.43 minimap px/s (mean 7.30, range 6.96 to
    7.62), ±1 px reader repeatability. *)

val ride_physics : Stick_walk.Move_physics.t
(** Measured on console A (Scarlet, 2026-12-02, 4 legs of 1500 ms west of
    Mesagoza West Gate on mesagoza_cortondo.pgm): median 13.3 minimap px/s
    (range 12.65 to 13.50), ±1 px reader repeatability. *)

val dash_physics : Stick_walk.Move_physics.t
(** Not measured: 20 minimap px/s, about 1.5 times {!ride_physics}, with four
    corrections and 6 px to arrive. To be measured as {!ride_physics} was, then
    replaced. *)

val physics_of :
  Stick_walk.Move_method.t -> (Stick_walk.Move_physics.t, string) result
(** Physics for an SV move method: {!Stick_walk.Move_method.Walk}, [Ride] and
    [Ride_dash] (not measured yet). *)

(** Result of checking the screen between walk moves. *)
type interrupt =
  | Continue  (** Normal overworld; keep walking. *)
  | Talk_started
      (** A story dialog or cutscene started; skip remaining waypoints. *)
  | Battle_started
      (** A battle the walk ends in (a walk's [end]: ["battle"]) showed its
          action menu; skip remaining waypoints. *)
  | Battle_over
      (** A wild battle (won or fled) or a call interrupted the walk and is
          over; re-read position and restart the current waypoint leg. *)

type game_steps = {
  read_position :
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** Read the player's current north-up position on the route's reference
          map, near [last], where the walk believes it is (a read or a
          dead-reckoned spot); [Ok None] when the minimap is temporarily
          unreadable. *)
  check_interrupt : unit -> (interrupt, Engine_run.Failure.cause) result;
      (** Check whether the overworld is still active, a story talk started, or
          a wild battle (won or fled) or a call interrupted and is over, so the
          walk resumes. *)
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
      (** Turn the camera to a compass heading in degrees clockwise from north.
      *)
  walk_forward : hold_ms:int -> unit;
      (** Hold the left stick forward for [hold_ms] and release. *)
  read_on_map :
    around:Stick_walk.Map_leg.point * float ->
    (Stick_walk.Map_leg.point, Engine_run.Failure.cause) result;
      (** Open the map and read the player's position there within [radius] of
          [hint] ([~around:(hint, radius)], {!Map_check.read}), for a read that
          disagrees with the hold ({!Walk_reads.check_reckoned}). *)
  wait_ms : int -> unit;
      (** Pause [ms] milliseconds before re-reading an unreadable minimap. *)
  log : string -> unit;  (** Log progress lines. *)
}
(** What waypoint walking reads and does in the game. *)

val walk_route :
  ?start:Stick_walk.Map_leg.point ->
  game_steps ->
  name:string ->
  by:Stick_walk.Move_method.t ->
  Stick_walk.Map_leg.waypoint list ->
  (unit, Engine_run.Failure.cause) result
(** Walk [waypoints] in order using [by]'s physics. Stops early if
    [steps.check_interrupt ()] reports [Talk_started] or [Battle_started], and
    restarts the current leg from a fresh position read after [Battle_over]. A
    far read that comes back at the same spot is where the player is
    ({!Walk_reads.read_near}), and estimates in a row carry over waypoints. A
    read after a hold far from the hold's dead-reckoned end is read again, then
    checked on the map ({!Walk_reads.check_reckoned}); a failed map check goes
    on from the dead-reckoned end, as one estimate. A first read more than 200
    px from the first waypoint is read again near it, and a battle with no
    plausible read after it goes on from where the walk stood before it. With
    [start] (where the plan says the walk starts), a first read more than 30 px
    from it gives way to [start] itself. A waypoint resumed after more than four
    battles or calls fails with [leg_interrupted]; the count starts again at
    each waypoint. A camera turn that fails over a wild battle turns again once
    the battle is over. Returns [leg_off_target] or [map_pin_not_read] on
    failure. *)

val of_travel : Sv_rules.Walk_args.travel -> Stick_walk.Move_method.t
(** A plan walk's [by]: on foot walks, a ride rides, a dash dashes. *)

val of_point : Sv_rules.Walk_args.point -> Stick_walk.Map_leg.point
(** A plan walk's map point. *)

val of_waypoint : Sv_rules.Walk_args.waypoint -> Stick_walk.Map_leg.waypoint
(** A plan walk's waypoint, for {!walk_route}. *)
