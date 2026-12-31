(** [gamepilot run --plan PLAN.json] and
    [gamepilot replay checkpoint WIRELOG PLAN.json]: one FRLG checkpoint plan
    through the checkpoint runner, live in a run folder of its own
    (Attached_run) or replayed from a wire log. *)

type flags = Pokemon_flags.checkpoint_flags = {
  state : string option;
  port : int;
  log_file : string option;
  party : string;
  center : string option;
  walk : bool;
  end_check_only : bool;
  grind_cap : int option;
}
(** The command's flags; a series' runs share them (Pokemon_flags). *)

val usage : string
(** [gamepilot run --plan]'s and [gamepilot replay checkpoint]'s usage lines. *)

val defaults : flags
(** {!Pokemon_flags.checkpoint_defaults}. *)

val parse : flags -> string list -> (flags, string) result
(** Parses the command's flags over [flags]; fails on an unknown flag, bad
    value, or [--party] with more than six members. *)

val with_logger :
  string option -> ((string -> unit) -> 'a) -> ('a, string) result
(** Runs [body] with a logger writing every line to stdout and, when a path is
    given, also to that file, closing it before returning or re-raising. Fails
    when the file cannot be opened. *)

val options :
  ?log:(string -> unit) ->
  flags ->
  (Frlg_checkpoints.Checkpoint_run.options, string) result
(** The checkpoint runner's options from [flags], logging through [log] (default
    [print_endline]). Fails when [--party] names more than six members. *)

val with_backend_frame_model :
  Frlg_checkpoints.Checkpoint_run.options ->
  Wire.backend option ->
  Frlg_checkpoints.Checkpoint_run.options
(** Sets [default_frame_model] and [rng_reset_mode] from the connected daemon's
    backend; unchanged when [None]. *)

val load_plan : string -> (Pokemon_engine.Plan.t, string) result
(** The plan in the file, checked, its hunts given their time limits
    (Frlg_actions.Hunt_time_limit). *)

val live :
  program_fields:(string -> (string * string) list) ->
  string ->
  string list ->
  (int, string) result
(** The plan on the daemon at --port, in a run folder of its own; the exit code.
    [program_fields]: run.json's program fields for a plan folder. On the
    Switch, a plan with an RNG action needs [--console ID] (its calibration's
    console) and fails as [no_console] before any button without it. *)

val replay : string -> string -> string list -> (int, string) result
(** [replay wirelog plan flags]: the plan replayed from the wire log; the exit
    code. *)
