(** One run of one checkpoint on the live emulator or the Switch: a run folder,
    a daemon logging to it, the checkpoint from its start state through
    Frlg_checkpoints.Checkpoint_run with its declared end, then the saves the
    outcome asks for while the session is still open, and the run's summary,
    KEEP and RESULTS.tsv row. A Stop pressed on the watch page is a failure
    ("stopped by user") that repeats, so the series stops too. *)

include module type of struct
  include Live_checkpoint
end

val keep_last_end :
  setup -> (string -> unit) -> Pokemon_engine.Pose.observed option -> unit
(** On the Switch, after a pass saved in the game (--save-after-pass): keeps its
    end as the console's last end ({!Last_end}), where the next [gamepilot run]
    starts; an unknown end is kept as unknown. *)

val stop_if_licence_in_use :
  picture:Wire.box ->
  log:(string -> unit) ->
  save_failure:(unit -> unit) ->
  (unit -> outcome) ->
  outcome
(** A Switch run and the console steps around it, stopped once the game was
    opened on another system ({!Switch.Licence_in_use}): a repeating failure,
    the run's own or, in the steps around it, one made here after
    [save_failure]. No reset, retry or relaunch follows. *)

val capped_note : setup -> checkpoint -> string
(** With --grind-battles: the run line's note of the grind cap and the
    postconditions it skipped; [""] otherwise. *)

val run :
  setup ->
  checkpoint ->
  int ->
  attempt:int ->
  already_at_start:bool ->
  progress:(Engine_run.Checkpoint_trials.run option -> Wire.Watch_run.t) ->
  (Run_record.t * outcome, string) result
(** Attempt [attempt] of run [n] of the checkpoint: its folder and how it ended.
    [already_at_start]: on the Switch, chained from a pass, so no soft reset.
    [progress] is the chain for the watch page before the attempt ([None]) and
    after it. *)
