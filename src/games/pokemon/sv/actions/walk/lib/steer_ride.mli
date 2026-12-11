(** A ride along a route's points in one hold: the left stick held forward
    (dashing when asked) across short queued chunks, the minimap read between
    them, and the camera steered with the right stick toward a point ahead on
    the route (pure pursuit). Not in the fork, which stops at every point. *)

type game_steps = {
  queue : Wire.command list -> unit;
      (** Queue presses behind those queued; returns once the daemon took them,
          so a stick held into the next press stays held. *)
  wait_until : float -> unit;
      (** Return at daemon time [t_ms] (the first frame at or past it). *)
  submit : Wire.command list -> unit;
      (** Send presses and return once they are done. *)
  read_position :
    last:Stick_walk.Map_leg.point option ->
    (Stick_walk.Map_leg.point option, Engine_run.Failure.cause) result;
      (** The player's position on the route's map, searched near [last]. *)
  read_north : unit -> float option;
      (** {!Sv_readers.Radar_north}'s angle on the latest frame. *)
  overworld : unit -> bool;  (** The overworld shows (no battle, no dialog). *)
  now : unit -> float;  (** Daemon time, ms. *)
  log : string -> unit;
}
(** What a steered ride reads and does in the game. *)

type rider = { steps : game_steps; dash_from_px : float option }
(** A walk's steered rides: dashing when the route left is [dash_from_px] or
    longer. *)

(** How a ride ended, the stick let go; [passed]: the route's points behind. *)
type ending =
  | Arrived of Stick_walk.Map_leg.point
      (** A trusted read at the route's last point or past it. *)
  | Interrupted of { at : Stick_walk.Map_leg.point; passed : int }
      (** The overworld went (a battle, a call); the last trusted read. *)
  | Lost of {
      from : Stick_walk.Map_leg.point;
      heading : float;
      ridden_ms : int;
      passed : int;
    }  (** No trusted read for {!max_doubts} chunks, or out of time. *)

val chunk_ms : int
(** One queued chunk's hold (300 ms): the time between two reads. *)

val max_doubts : int
(** Chunks in a row with no trusted read before the ride stops (3). *)

val ride :
  game_steps ->
  physics:Stick_walk.Move_physics.t ->
  dash:bool ->
  from:Stick_walk.Map_leg.point ->
  prev:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  (ending, Engine_run.Failure.cause) result
(** Ride from [from] (a read) along [prev] then the points, from the route's
    nearest segment. A read is trusted within reach of the spot reckoned from
    the last trusted one; the heading turns only on two trusted reads in a row.
*)

val needs_turn : game_steps -> heading:float -> bool
(** The camera is over 60 degrees off [heading], or its N does not read: the
    camera turns before the ride. *)

val start_heading :
  physics:Stick_walk.Move_physics.t ->
  from:Stick_walk.Map_leg.point ->
  prev:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint list ->
  float
(** The bearing from [from] to the ride's first point ahead on the route. *)
