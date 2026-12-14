(** The timed legs of a walk that ends in an area change (a plan's
    ["end": "area_change"], {!Sv_rules.Walk_args.Area_change}): each leg's hold
    stops, the stick let go, the moment the overworld, once seen, goes, as
    {!Timed_hold} does; when the overworld comes back with no battle in between
    (the fade into a load and out of it: a tunnel, stairs, a gate) the hold left
    is dropped and so are the legs after it. A wild battle on the way is met as
    {!Timed_hold.hold} meets it, and its leg resumes. GamePilot's own: the
    fork's walks time their legs. *)

type game_steps = {
  hold : Timed_hold.game_steps;
      (** The race, the check of what showed, the turn back after a battle. *)
  read_overworld : unit -> bool;
      (** {!Sv_readers.Overworld.shown} on a fresh frame. *)
}
(** What an area change's legs read and do in the game. *)

(** How one leg's hold ended. *)
type outcome =
  | Faded
      (** The overworld went and did not come back as a battle's end: a load
          (the overworld came back after it), or a screen still off the
          overworld when the check gave up (a long load, a scene). *)
  | Ran_out  (** The hold ran its time with no fade. *)

val hold :
  game_steps ->
  send:(Sv_actions.Story_input.submit -> hold_ms:int -> unit) ->
  hold_ms:int ->
  (outcome, Engine_run.Failure.cause) result
(** [send]'s hold for [hold_ms], raced against the overworld going. Overworld
    already back at the first read after the stop is a flicker of the reader,
    and the hold resumes for its time left, as after a wild battle;
    [leg_interrupted] after 3 resumes. *)

val until_faded :
  failed:(string -> string -> Engine_run.Failure.cause) ->
  ('leg -> (outcome, Engine_run.Failure.cause) result) ->
  'leg list ->
  (unit, Engine_run.Failure.cause) result
(** Each leg in turn until one ends [Faded]; [no_area_change] when they all run
    out with no fade. *)
