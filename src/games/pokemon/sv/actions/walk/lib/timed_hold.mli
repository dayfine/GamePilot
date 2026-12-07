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
  log : string -> unit;
}
(** What a timed hold reads and does in the game. *)

val hold :
  game_steps ->
  send:(Sv_actions.Story_input.submit -> hold_ms:int -> unit) ->
  hold_ms:int ->
  (unit, Engine_run.Failure.cause) result
(** [send]'s hold for [hold_ms], resumed after each wild battle or brief loss of
    the overworld for the time left. [Ok] also when a talk or the battle the
    walk ends in starts: the walk's next leg sees it. [leg_interrupted] after 3
    resumes. *)

val in_turn :
  stop:(unit -> bool) ->
  on_stop:(unit -> unit) ->
  ('a -> (unit, 'e) result) ->
  'a list ->
  (unit, 'e) result
(** A walk's legs or stick moves played in turn; before each after the first,
    [stop] skips the rest, after [on_stop]. *)
