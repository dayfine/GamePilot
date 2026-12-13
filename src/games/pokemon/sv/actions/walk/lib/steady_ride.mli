(** A ride's steady stretch: a route's [steady] waypoints (a narrow ridge over
    the sea), ridden in short slow holds rather than one steered hold
    ({!Steered_route}). The ride moves only from a fix ({!Steady_fix}), so a
    misread never sends it off the ridge. Ours: the fork never reads the
    position. *)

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
(** The left stick's forward tilt on a steady stretch. *)

val tilt_speed : float
(** The ride's speed at {!tilt}, in minimap px a second; each hold is sized at
    it. *)

val step_px : float
(** The most one hold covers, in minimap px: a misjudged hold costs at most this
    much, less than the ridge is long and the sea is near. *)

val stall_px : float
(** A hold whose fix lies this close to where it began moved nothing. *)

val max_blocked : int
(** Blocked holds in a row, each followed by a step aside, before the ride
    fails. *)

val ride :
  Map_walk.game_steps ->
  game_steps ->
  name:string ->
  prev:Stick_walk.Map_leg.point ->
  from:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  (Stick_walk.Map_leg.point * bool, Engine_run.Failure.cause) result
(** Ride from [from] (a hint) through the points, each in turn, the stick
    pointed off the camera's heading: the last fix, and whether a talk or battle
    stopped the walk. [steady_no_fix] when reads disagree after a few short
    blind steps; [steady_blocked] after {!max_blocked} useless step-asides. *)
