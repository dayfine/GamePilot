(** One run of a PLZA checkpoint as attempts, each after the first from the
    latest autosave: when to reload and try again, and how the run ends. An
    attempt off its start ([chain_off_start]) that did not begin with a reload
    gets one, where the fork's chain stops (PokemonLZA_AutoStoryGame.cpp). Then
    the plan's [retries] ({!Engine_run.Checkpoint_trials.attempts}) reload after
    a failure that does not repeat, as the fork's engine does
    (Pokemon_StoryEngine.cpp); but the fork tries every checkpoint 3 times, here
    only a plan that names [retries], so other failures stop for a look. *)

type failure = {
  at : string;  (** Where it failed: ["start"], ["#1 to_the_center"]. *)
  reason : string;
  repeats : bool;
      (** Another attempt from the same screen fails the same way. *)
  off_start : bool;  (** The console was not at the checkpoint's start. *)
}
(** A failed attempt. *)

(** How a run, or one attempt, ended. *)
type outcome =
  | Passed  (** The checkpoint's events all passed. *)
  | Failed of failure  (** Where and why it failed. *)

val off_start : Engine_run.Failure.cause -> bool
(** [chain_off_start], from a start check. *)

val of_cause : at:string -> Engine_run.Failure.cause -> outcome
(** A failure at [at] for this cause (["code: detail"]), off its start by
    {!off_start}. *)

val of_failure : Plza_engine.Failure.t -> outcome
(** The runner's failure at ["#<n> <event>"], off its start when its handler's
    cause is. *)

val trial : outcome -> Engine_run.Checkpoint_trials.run
(** What the series' policy sees of a run. *)

val run :
  has_start:bool ->
  retries:int ->
  reload_first:bool ->
  log:(string -> unit) ->
  (attempt:int -> reload:bool -> outcome) ->
  outcome
(** [run ~has_start ~retries ~reload_first ~log attempt]: attempts 1, 2, ...
    until one passes or the run fails; [reload] for every attempt but the first,
    and for the first when [reload_first]. Each reload's reason goes to [log].
*)
