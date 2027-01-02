(** Multi-console runtime: unified run folder, one daemon per slot, and shared
    cancellation across slots (docs/design/Multi-Console-Programs.md).

    Spawns one [gamepilot_daemon] per claimed slot or attaches to each
    configured Switch slot's persistent watch session without modifying the
    daemon, organises per-slot logs under [<dir>/slots/<slot>/] beside a shared
    [coord.jsonl], and wires a shared {!Multi_console.Scope.t} so Stop, Ctrl-C,
    or [Fail_fast] cancels every slot cleanly. *)

type slot_paths = {
  slot : string;  (** Logical slot label. *)
  dir : string;  (** Per-slot directory ([<run_dir>/slots/<slot>]). *)
  wire_log : string;  (** Per-slot wire log ([<dir>/wire.jsonl]). *)
  out_file : string;  (** Per-slot daemon output log ([<dir>/daemon.log]). *)
}
(** Filesystem paths for one slot inside a unified multi-slot run folder. *)

type folder = {
  dir : string;  (** Root unified run folder. *)
  coord_log : string;  (** Coordination log path ([<dir>/coord.jsonl]). *)
  slots : slot_paths list;  (** Per-slot subdirectories in slot order. *)
}
(** Unified run folder layout for a coordinated multi-slot job. *)

type slot_config = private {
  slot : string;  (** Logical slot label (e.g. ["left"], ["host"]). *)
  role : string;  (** Role label from the program descriptor. *)
  target : Daemon_process.target;  (** Held target for this slot. *)
  viewport : string option;  (** Optional Switch [--viewport] value. *)
  daemon_flags : string list;  (** Extra flags passed to the daemon. *)
  watch : Daemon_process.watch option;  (** Optional watch-page settings. *)
  options : (string * string) list;  (** Effective options for this slot. *)
}
(** Launch configuration for one console slot. *)

val make_slot_config :
  ?viewport:string ->
  ?daemon_flags:string list ->
  ?watch:Daemon_process.watch ->
  ?options:(string * string) list ->
  slot:string ->
  role:string ->
  target:Daemon_process.target ->
  unit ->
  slot_config
(** Builds a {!slot_config}, defaulting optional fields to [None] or [[]]. *)

type slot_daemon = {
  config : slot_config;  (** Original slot configuration. *)
  paths : slot_paths;  (** Slot folder, wire log, and daemon log paths. *)
  daemon : Daemon_process.t;  (** Running daemon process and bound ports. *)
}
(** Running daemon bound to one console slot. *)

type 'a runner_steps = {
  start_daemon :
    slot:slot_config -> paths:slot_paths -> (Daemon_process.t, string) result;
      (** Spawns one slot's daemon process. *)
  stop_daemon : Daemon_process.t -> unit;
      (** Stops one slot's daemon process cleanly. *)
  run_session :
    scope:Multi_console.Scope.t ->
    slot:slot_daemon ->
    (unit -> ('a, string) result) ->
    ('a, string) result;
      (** Runs one slot's body inside its effect session with stop wiring. *)
}
(** Pluggable daemon and session operations for live runs and unit tests. *)

type context = {
  folder : folder;  (** Unified run folder and per-slot paths. *)
  scope : Multi_console.Scope.t;
      (** Shared root cancellation scope for the whole run. *)
  coord_log : Multi_console.Coord_log.recorder;
      (** Recorder writing coordination events to [coord.jsonl]. *)
  daemons : slot_daemon list;
      (** Running daemons in the order of the input slot configs. *)
}
(** Active multi-console runtime passed to a coordinator. *)

val prepare_folder : dir:string -> slots:string list -> (folder, string) result
(** Creates [dir] and [<dir>/slots/<slot>/] for each slot, rejecting empty or
    duplicate slot names. *)

val live_runner_steps :
  daemon:string -> checkpoint:string -> unit -> 'a runner_steps
(** Production {!runner_steps} backed by {!Daemon_process} and {!Daemon_run}. *)

val request_stop : context -> reason:string -> unit
(** Cancels the shared root scope and asks every held console target in
    [context] to stop. *)

val with_run :
  steps:_ runner_steps ->
  dir:string ->
  slots:slot_config list ->
  (context -> ('a, string) result) ->
  ('a, string) result
(** Prepares the unified run folder, opens [coord.jsonl], spawns one daemon per
    slot (rolling back started daemons on failure), runs the coordinator body,
    and tears down all daemons in reverse order on exit. *)

val run_phase :
  steps:'a runner_steps ->
  context ->
  policy:Multi_console.policy ->
  (scope:Multi_console.Scope.t -> slot:slot_daemon -> ('a, string) result) ->
  'a Multi_console.slot_result list
(** Runs one coordinated phase across all slots in [context], binding each slot
    thread to its session and cancelling siblings via the shared scope under
    {!Multi_console.Fail_fast}. *)
