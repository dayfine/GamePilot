(** A ride's steady stretch: a route's [steady] waypoints (a narrow ridge over
    the sea, 12.02's neck on south_province_six), ridden in short slow holds
    rather than one steered hold ({!Steered_route}). The ride moves only from
    two agreeing reads near the route's line and not in the sea, so a misread
    never sends it off the ridge. Ours: the fork never reads the position. *)

type game_steps = {
  ride_slowly : stick_deg:float -> hold_ms:int -> int;
      (** Hold the left stick at {!tilt}, [stick_deg] clockwise of the camera's
          forward, for [hold_ms]; the ms held before the overworld went (a wild
          battle). *)
  on_land : Stick_walk.Map_leg.point -> bool option;
      (** Whether the route's map shows land at the point; [None] when there is
          no map to tell. *)
  read_heading : unit -> float option;
      (** The camera's compass heading from the minimap's N; [None] when the N
          does not read. *)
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

val stall_px : float
(** A hold whose fix lies this close to where it began moved nothing. *)

val max_blocked : int
(** Blocked holds in a row, each followed by a step aside, before the ride
    fails. *)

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
(** Ride from [from] (a hint) through the points, each reached in turn: the last
    fix, and whether a talk or battle stopped the walk. A hold that moves
    nothing steps aside; [steady_no_fix] when no two reads agree on the line,
    [steady_blocked] after more than {!max_blocked} blocked holds in a row. *)
