(** A ride's steady stretch: a route's [steady] waypoints (a narrow ridge over
    the sea, 12.02's neck on south_province_six), ridden in short slow holds
    rather than one steered hold ({!Steered_route}). Before each hold the ride
    stands and reads until two reads agree, each near the route's line and, as
    far as the map tells, on land; a read off the line or in the sea is never
    taken as a position, however it was read (minimap or map check). Each hold
    then aims a short way ahead along the line, at a reduced tilt, and covers at
    most {!step_px} even at the full ride's speed. The camera only turns
    standing, from agreeing reads, toward a point on the line ahead, so a turn
    is at most the angle to it from the band's edge.

    Ours: the fork's WorldNavigation never reads the player's position. *)

type game_steps = {
  ride_slowly : hold_ms:int -> int;
      (** Hold the left stick forward at {!tilt} for [hold_ms]; the ms held
          before the overworld went (a wild battle). *)
  on_land : Stick_walk.Map_leg.point -> bool option;
      (** Whether the route's map shows land at the point; [None] when there is
          no map to tell. *)
}
(** What riding steadily does in the game beyond a map walk's
    ({!Map_walk.game_steps}). *)

type points = { names : string list; steps : game_steps }
(** A route's steady waypoints, by name, and how they are ridden. *)

val tilt : float
(** The left stick's forward tilt on a steady stretch (0.5). TODO: calibrate the
    ride's speed at this tilt on the console; until then each hold is sized at
    the full ride's speed ({!Map_walk.ride_physics}), an upper bound. *)

val step_px : float
(** The most one hold covers (20 minimap px): a misjudged hold costs at most
    this much, less than the ridge is long and the sea is near. *)

val band_px : float
(** How far off the route's line (12 px) a read may lie and still be a position:
    the ridge's half-width plus the reader's repeat. *)

val agree_px : float
(** Two reads this close (6 px) agree. *)

val reads_per_fix : int
(** Reads before a fix fails (8), two of them map checks. *)

val ride :
  Map_walk.game_steps ->
  game_steps ->
  name:string ->
  prev:Stick_walk.Map_leg.point ->
  from:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  (Stick_walk.Map_leg.point * bool, Engine_run.Failure.cause) result
(** [ride walk steps ~name ~prev ~from points]: ride from [from] (a hint) along
    the line from [prev] through [points], steadily, until the last is passed:
    the last fix, and whether a talk or battle stopped the walk. [steady_no_fix]
    when no two reads agree on the line; [leg_off_target] when the stretch is
    not ridden in its holds; [leg_interrupted] after too many wild battles. *)
