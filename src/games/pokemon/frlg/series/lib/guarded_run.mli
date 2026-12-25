(** One run in its session and the console steps after it, never losing a shiny
    the run caught and has not saved: every way it can fail then ends the
    series, since the next attempt would reload the save. *)

open Live_checkpoint

type t = {
  log : string -> unit;
  held : Frlg_actions.Unsaved_shiny.t;
      (** The run's own, from its start through the save after its pass. *)
  reset_mode : Frlg_actions.Rng_reset.mode;
      (** Where a run left for a person is parked. *)
}
(** What a run is guarded with. *)

val session_failed :
  Frlg_actions.Unsaved_shiny.t -> Live_run.Daemon_run.failed -> outcome
(** The outcome of a session that failed ({!Live_run.Daemon_run.in_session});
    with a shiny held, a repeating one that names it. *)

val raised : t -> exn -> outcome * Checkpoints_series.Console_runs.outcome
(** A run cut off by an unexpected error; with a shiny held the console is
    parked on HOME and the run is left for a person. *)

val stopped : t -> at:string -> string -> outcome
(** A Stop, logged; a shiny held is logged as unsaved. *)

val steps_after :
  t ->
  next_frame:string option ->
  Checkpoints_series.Console_runs.step list ->
  outcome ->
  outcome
(** The steps after a run that ended so. A save that fails with a shiny held
    leaves the run for a person; a pass that did not save it logs that. *)

val stop_if_licence_in_use :
  t ->
  picture:Wire.box ->
  save_failure:(unit -> unit) ->
  (unit -> outcome) ->
  outcome
(** A Switch run and the console steps around it, stopped once the game was
    opened on another system ({!Switch.Licence_in_use}): a repeating failure,
    the run's own or, in the steps around it, one made here before
    [save_failure]. No reset, retry or relaunch follows. *)

val on_switch :
  t ->
  picture:Wire.box ->
  save_failure:(unit -> unit) ->
  next_frame:string option ->
  save_after_pass:bool ->
  (unit -> outcome * Checkpoints_series.Console_runs.outcome) ->
  outcome
(** A Switch run, then its steps ({!steps_after}), in {!stop_if_licence_in_use}.
*)

val when_lost : t -> (unit -> outcome) -> outcome
(** The session's body. A lost daemon or a stalled capture goes on to
    {!session_failed}; with a shiny held it is logged first and HOME is pressed
    if the daemon still answers ({!Frlg_actions.Rng_reset.hand_over_lost}). *)
