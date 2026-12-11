(** Whether a waypoint walk that arrived on a dead-reckoned spot is really
    there: the estimate stands only once two minimap reads in a row agree
    ({!Walk_reads.agreed_read}) inside the waypoint's radius, or the map check
    reads the player there, so a walk that lost its way does not pass on an
    estimate.

    Ours, not a port: the fork's AutoStory walks (PokemonSV WorldNavigation)
    move on timed holds and marker realignments and never read the player's map
    position, so they have no arrival to confirm. *)

(** What the reads say about an arrival. *)
type verdict =
  | Confirmed of Stick_walk.Map_leg.point option
      (** the walk is at the waypoint, here: a read put it there, two reads
          agree on an estimate inside the radius, or the map check read it there
      *)
  | Elsewhere of Stick_walk.Map_leg.point
      (** the player is here, outside the radius: two reads agree (read on the
          map when far from the estimate), or the map check read it here when
          none agree; the walk goes on from here *)
  | Unconfirmed
      (** no two reads agree and the map check between the estimate and the pin
          does not read, or two agree far off the estimate and the map check
          does not read them: the estimate stays an estimate *)

val radius : Stick_walk.Move_physics.t -> Stick_walk.Map_leg.waypoint -> float
(** The larger of the physics' arrival distance and the waypoint's stop radius.
*)

val check :
  Walk_reads.game_steps ->
  Stick_walk.Move_physics.t ->
  Stick_walk.Map_leg.waypoint ->
  Stick_walk.Map_leg.point option ->
  reckoned:int ->
  (verdict, Engine_run.Failure.cause) result
(** [check steps physics w pos ~reckoned]: an arrival at [pos], logged. A read
    [pos] ([reckoned = 0]) stands; an estimate stands once two reads agree near
    it, or on the map check when two agree far off it or none agree; else it
    stays [Unconfirmed]. *)

val check_map_checks : int
(** The most map checks {!check} opens (1). *)

val at_walk_end :
  name:string ->
  Stick_walk.Map_leg.waypoint list ->
  Stick_walk.Map_leg.point option option * bool * int ->
  (unit, Engine_run.Failure.cause) result
(** [at_walk_end ~name waypoints (pos, stopped, reckoned)]: a walk that ran to
    its last waypoint (not [stopped] by a talk or battle) and arrived there on
    an unconfirmed estimate ([reckoned > 0]) fails with [arrival_not_confirmed].
*)
