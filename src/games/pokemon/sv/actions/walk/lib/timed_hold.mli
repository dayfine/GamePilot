(** A walk's timed hold of the stick (a ride's leg) that a wild battle does not
    swallow: the hold ends early when the overworld, once seen, is gone; after a
    wild battle it turns back to its heading and holds for the time it had left,
    as a route walk resumes its waypoint. *)

type game_steps = {
  race : Wire.command list -> stop:(Story_walk.screen -> bool) -> bool;
      (** {!Walk_and_talk.game_steps}' [race]: [true] when [stop] ended it. *)
  check_interrupt :
    unit -> (Map_walk.interrupt, Engine_run.Failure.cause) result;
      (** What showed when the overworld went, as a route walk checks it. *)
  face_heading : unit -> (unit, Engine_run.Failure.cause) result;
      (** Turn back to the hold's heading after a battle. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
      (** A failure of that kind with that text, as the walk words it. *)
  log : string -> unit;
}
(** What a timed hold reads and does in the game. *)

val walk_release_ms : int
(** The release after a walk's forward hold (400 ms). *)

val send_forward :
  ?by:Sv_rules.Walk_args.travel ->
  Sv_actions.Story_input.submit ->
  hold_ms:int ->
  unit
(** The stick held forward for [hold_ms] by [by] (default on foot; a dash
    dashes), then released; nothing for a hold of 0 or less. *)

val cut_after :
  race:(Wire.command list -> stop:(Story_walk.screen -> bool) -> bool) ->
  now:(unit -> float) ->
  send:((Wire.command list -> unit) -> hold_ms:int -> unit) ->
  hold_ms:int ->
  int option
(** [send]'s hold for [hold_ms] through [race], stopped (the stick let go) the
    moment the overworld, once seen, goes: [Some] ms it ran before the stop,
    [None] when it ran whole. *)

val hold_measured :
  by:Sv_rules.Walk_args.travel ->
  race:(Wire.command list -> stop:(Story_walk.screen -> bool) -> bool) ->
  now:(unit -> float) ->
  submit:Sv_actions.Story_input.submit ->
  hold_ms:int ->
  int
(** {!send_forward}'s hold for [hold_ms] and the ms it ran: a mounted hold
    races, and ends when the overworld, once seen, goes (a wild battle stops the
    ride there); on foot (doors and ladders hide the map) it runs blind, and
    counts whole. A map walk's hold ({!Map_walk}). *)

val ride_at_tilt :
  tilt:float ->
  stick_deg:float ->
  race:(Wire.command list -> stop:(Story_walk.screen -> bool) -> bool) ->
  now:(unit -> float) ->
  hold_ms:int ->
  int
(** A ride's {!hold_measured} with the stick at [tilt] only, [stick_deg] degrees
    clockwise of the camera's forward, for a steady stretch
    ({!Steady_ride.tilt}). *)

val hold :
  game_steps ->
  send:(Sv_actions.Story_input.submit -> hold_ms:int -> unit) ->
  hold_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [send]'s hold for [hold_ms], resumed after each wild battle or brief loss of
    the overworld for the time left. [Ok] also when a talk or the battle the
    walk ends in starts: the walk's next leg sees it. [leg_interrupted] after 3
    resumes. *)
