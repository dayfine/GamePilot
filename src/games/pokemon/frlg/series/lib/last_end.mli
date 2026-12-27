(** Where the console's last save stands, kept in the states folder as
    [<console id>.last_end.json] (["console"] with no configured console): the
    end pose of the last checkpoint that passed and saved on the console, or the
    pose at a save a plan's own event made since. It carries the place from one
    [gamepilot run] to the next, as a series carries it from one checkpoint to
    the next. *)

val path : states:string -> console_id:string option -> string
(** The file the console's last end is kept in. *)

val load :
  states:string ->
  console_id:string option ->
  (Pokemon_engine.Pose.observed option, string) result
(** [Ok None] when no end was kept, or it was kept as unknown. *)

val write :
  states:string ->
  console_id:string option ->
  Pokemon_engine.Pose.observed option ->
  (unit, string) result
(** Keeps the end, making the states folder when it is missing. [None], a save
    whose place is not known, is kept as [null]: the next run then starts from
    an unknown place ({!Console_start}), not from an older save's. *)

val on_saved :
  states:string ->
  console_id:string option ->
  log:(string -> unit) ->
  Daemon_process.backend ->
  (Pokemon_engine.Pose.observed option -> unit) option
(** {!Frlg_checkpoints.Checkpoint_run.run}'s [on_saved]: a plan's own save keeps
    its place as the last end, with [--no-save-after-pass] too. [None] on mGBA
    and in a dry run, whose saves are not the console's. *)

val after_pass :
  states:string ->
  console_id:string option ->
  log:(string -> unit) ->
  Daemon_process.backend ->
  Pokemon_engine.Pose.observed option ->
  unit
(** Keeps where a pass that saved in the game ended. An unknown end (a roaming
    hunt's, {!Frlg_actions.Checkpoint_state.wandered}) replaces the older one
    too. Nothing on mGBA or in a dry run. *)
