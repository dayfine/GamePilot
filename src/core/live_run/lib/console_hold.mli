(** A command's hold on the console it drives (docs/design/Console-Control.md,
    docs/design/Console-Watch-Session.md): attaches configured Switch runs to
    the console's persistent watch session via {!Run_slot}, or takes a console
    claim for mGBA, sessions, unconfigured boards, and exclusive [~attach:false]
    commands. A dry run drives no console and takes no hold. *)

val backend_of_console : Console_config.console -> Daemon_process.backend
(** The backend a configured console's daemon starts on. *)

val key : Console_config.t -> Daemon_process.backend -> string option
(** The console's claim key: the ID of the configured console with the same
    controller serial port (or mGBA port), else ["serial-<digest>"] for an
    unconfigured board, ["mgba-<port>"] for an unconfigured mGBA; [None] for a
    dry run. *)

val console_id : Console_config.t -> Daemon_process.backend -> string option
(** The ID of the configured console the backend drives, the one whose claim
    {!key} names: the console with the same controller serial port (or mGBA
    port). [None] for an unconfigured board or a dry run: no
    [GAMEPILOT_CONSOLE_ID] fallback. *)

val run_id : string -> string
(** A run's ID: [$GAMEPILOT_RUN_ID] when set (a detached run, its ID chosen by
    the command that started it), else the label and the local time,
    ["<label>-YYYYMMDD-HHMMSS"]. *)

val series_label : Run_record.info -> string
(** A series' label: its program's name, else its checkpoint range. *)

type session_steps = Stale_session.session_steps = {
  start_session : console:string -> (string, string) result;
      (** Starts a detached session for [console]; returns its log file path. *)
  wait_for_daemon : root:string -> string -> Session_start.started;
      (** Waits for [console]'s session claim to publish a daemon port. *)
  stop_session : root:string -> string -> owner:string -> (unit, string) result;
      (** Stops a stale session claim and waits for it to free. *)
  daemon_mtime : unit -> float option;
      (** Modification time of the current daemon binary, for staleness checks.
      *)
  lease_holder : port:int -> string option;
      (** Active input lease holder on [port], or [None] when free. *)
}
(** How {!with_target} starts, checks, stops and awaits a console's persistent
    watch session. *)

val default_session_steps : session_steps
(** Real session steps: {!Session_start.detached},
    {!Session_start.wait_for_daemon} (15 s), {!Stale_session.stop_session},
    {!Stale_session.file_mtime} and {!Stale_session.lease_holder}. *)

val with_attach_options :
  ?daemon:string -> ?keep_session:bool -> ?watch_port:int -> (unit -> 'a) -> 'a
(** Scopes default [~daemon], [~keep_session] and explicit [~watch_port] attach
    options for nested {!with_target} calls. *)

val with_inherited_claim : Console_claim.Claim.held -> (unit -> 'a) -> 'a
(** Runs a thunk while making [held] the active console claim for any nested
    {!with_target} calls (used by multi-program sequences to hold one claim
    across all steps without re-taking or releasing it). *)

val with_inherited_target : Daemon_process.target -> (unit -> 'a) -> 'a
(** Runs a thunk while reusing [target] (claim, attached session, or dry run)
    for any nested {!with_target} calls without re-taking or releasing it. *)

val with_target :
  ?held:Console_claim.Claim.held ->
  ?root:string ->
  ?consoles:Console_config.t ->
  ?attach:bool ->
  ?daemon:string ->
  ?keep_session:bool ->
  ?watch_port:int ->
  ?warn:(string -> unit) ->
  ?session_steps:session_steps ->
  ?run_folder:string ->
  ?args:string list ->
  Daemon_process.backend ->
  kind:Console_claim.Claim_record.kind ->
  id:string ->
  busy:(string -> 'a) ->
  (Daemon_process.target -> 'a) ->
  ('a, string) result
(** Runs the body on the console's target: attaches to its persistent watch
    session via {!Run_slot} for a configured Switch run when [attach] is [true]
    (warning when [watch_port] is set), else takes an exclusive claim. Calls
    [busy] on contention or refusal. *)

val busy_exit : string -> int
(** A command's [busy]: prints who holds the console and gives exit code 1. *)

val acquire_slot :
  ?run_folder:string ->
  root:string ->
  string ->
  id:string ->
  owner:string ->
  (Run_slot.handle, string) result
(** Acquires a console's {!Run_slot} for a run, formatting contention errors. *)

val end_toggle :
  ?session_port:int ->
  root:string ->
  string ->
  Console_claim.Claim_record.kind ->
  unit
(** Clears any manual keep-awake toggle on [Run], restoring the session default.
*)
