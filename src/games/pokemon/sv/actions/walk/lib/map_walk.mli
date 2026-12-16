(** Closed-loop waypoint walking for Scarlet and Violet overworld routes
    (docs/design/Waypoint-Movement.md). Uses {!Stick_walk.Map_leg} to plan each
    leg from minimap position reads ({!Sv_readers.Minimap_position}), points the
    left stick off the camera's heading ({!Camera_stick}) when the minimap's N
    reads, and turns the camera through {!Camera_turn.face} otherwise. *)

val walk_physics : Stick_walk.Move_physics.t
(** On foot: 7.43 minimap px/s, the median measured; the reader repeats to ±1
    px. *)

val ride_physics : Stick_walk.Move_physics.t
(** On a ride: 13.3 minimap px/s, the median measured; the reader repeats to ±1
    px. *)

val dash_physics : Stick_walk.Move_physics.t
(** Dashing: 20 minimap px/s, a guess at 1.5 times {!ride_physics}, with four
    corrections and 6 px to arrive. *)

val physics_of :
  Stick_walk.Move_method.t -> (Stick_walk.Move_physics.t, string) result
(** Physics for an SV move method: {!Stick_walk.Move_method.Walk}, [Ride] and
    [Ride_dash]. *)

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
          over; restart the current waypoint leg from a read checked against
          where the hold had taken the player, else from that dead-reckoned
          spot, an estimate. *)

type game_steps = {
  read_position :
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** Read the player's current north-up position on the route's reference
          map, near [last], where the walk believes it is (a read or a
          dead-reckoned spot); [Ok None] when the minimap is temporarily
          unreadable. *)
  check_interrupt : unit -> (interrupt, Engine_run.Failure.cause) result;
      (** What the screen shows between two moves of the walk. *)
  read_camera_heading : unit -> float option;
      (** The camera's compass heading from the minimap's N; [None] when the N
          does not read. *)
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
      (** Turn the camera to a compass heading in degrees clockwise from north.
      *)
  walk_forward : stick_deg:float -> hold_ms:int -> int;
      (** Hold the left stick [stick_deg] clockwise of the camera's forward for
          [hold_ms]; the ride's ms for the distance covered before the overworld
          went ({!Long_dash} converts a dash's), or [hold_ms] on foot. *)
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

val face :
  game_steps -> heading_deg:float -> (unit, Engine_run.Failure.cause) result
(** [steps.face], checked for an interrupt when it fails: a wild battle that
    starts in the turn hides the minimap's N, so it is fought
    ([check_interrupt]) and the turn made once more; else the turn's failure. *)

val keep_heading_deg : float
(** Largest heading gap (15 deg) where a [direction_unread] turn keeps the
    previous turn's heading instead of failing the leg. *)

val estimate_hold_ms : int
(** The longest hold from an estimate (3000 ms): a spot no read confirmed
    ({!Dead_reckoning}) is held from that long, then read. *)

val max_resumes : int
(** Restarts of one waypoint's leg (a wild battle or call, or an arrival the
    reads put elsewhere) before the walk fails [leg_interrupted] (8). *)

val walk_route :
  ?start:Stick_walk.Map_leg.point ->
  ?start_unread:bool ->
  ?confirm:string list ->
  game_steps ->
  name:string ->
  by:Stick_walk.Move_method.t ->
  Stick_walk.Map_leg.waypoint list ->
  (unit, Engine_run.Failure.cause) result
(** Walk [waypoints] in order by [by], from [start] once two reads agree by it
    (as given, unread, when [start_unread]). Stops early on [Talk_started] or
    [Battle_started], resumes after [Battle_over]; arrivals stand as
    {!Arrival_check} says, [confirm] ones as {!Confirm_arrival} does. *)

val checked_physics :
  Stick_walk.Move_method.t ->
  (Stick_walk.Move_physics.t, Engine_run.Failure.cause) result
(** {!physics_of}, its error a [bad_args] failure. *)

val walk_waypoints :
  ?confirm:string list ->
  game_steps ->
  name:string ->
  Stick_walk.Move_physics.t ->
  from:Stick_walk.Map_leg.point option ->
  prev:Stick_walk.Map_leg.point option ->
  Stick_walk.Map_leg.waypoint list ->
  ( Stick_walk.Map_leg.point option option * bool * int,
    Engine_run.Failure.cause )
  result
(** {!walk_route}'s walk at the given physics from [from] ([None]: read first),
    its line from [prev], without the end check: the last position, whether a
    talk or battle stopped the walk, and the estimates in a row behind it. *)
