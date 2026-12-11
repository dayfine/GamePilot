(** A ride along a course in one hold: the left stick held forward (dashing when
    asked) across short queued chunks, the minimap read between them, and the
    camera steered with the right stick toward the point the course gives. Not
    in the fork, which stops at every point. *)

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
  log : string -> unit;  (** Log a progress line. *)
}
(** What a steered ride reads and does in the game. *)

type rider = { steps : game_steps; dash_from_px : float option }
(** A walk's steered rides: dashing when the route left to the next stop is
    [dash_from_px] or longer ({!Sv_rules.Walk_args.route}). *)

type course = {
  start : int;  (** The points behind at the ride's start. *)
  length_px : float;  (** Its length from the ride's start, for its time. *)
  steer_at :
    passed:int ->
    Stick_walk.Map_leg.point ->
    (int * Stick_walk.Map_leg.point) option;
      (** From a read and the points behind: the points now behind and the point
          to steer at; [None] once past the last. *)
}
(** Where a ride goes ({!Steered_route}'s route). *)

(** How a ride ended, the stick let go; [passed]: the course's points behind. *)
type ending =
  | Arrived of Stick_walk.Map_leg.point
      (** A trusted read past the course's last point. *)
  | Interrupted of { at : Stick_walk.Map_leg.point; passed : int }
      (** The overworld went (a battle, a call); the last trusted read. *)
  | Lost of {
      from : Stick_walk.Map_leg.point;
      heading : float;
      ridden_ms : int;
      passed : int;
    }
      (** No trusted read for {!max_doubts} chunks, no read steered on for
          {!max_blind_ms}, or out of time. [from]: the last read the ride
          steered on (a trusted read that did not agree may have slid off the
          player), [ridden_ms] since it. *)

val chunk_ms : int
(** One queued chunk's hold (300 ms): the time between two reads. *)

val max_doubts : int
(** Chunks in a row with no trusted read before the ride stops (3). *)

val max_blind_ms : int
(** The longest the ride goes on with no read to steer on (four chunks, 1200
    ms): trusted reads that do not agree, as on a narrow ridge whose minimap
    match slides along it, would otherwise let it ride on unsteered. *)

val ride :
  game_steps ->
  physics:Stick_walk.Move_physics.t ->
  dash:bool ->
  from:Stick_walk.Map_leg.point ->
  course ->
  (ending, Engine_run.Failure.cause) result
(** Ride from [from] (a read) along the course. A read is trusted within reach
    of the spot reckoned from the last trusted one; the heading turns only on
    two reads in a row that agree with that spot. [bad_stick] for a tilt out of
    range. *)

val needs_turn : game_steps -> heading:float -> bool
(** The camera is over 60 degrees off [heading], or its N does not read: the
    camera turns before the ride. *)
