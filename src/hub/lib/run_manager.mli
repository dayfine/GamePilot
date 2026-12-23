(** Process lifecycle, log capture, and one-run-per-console locking for runs
    dispatched by [gamepilot ui], combined with {!External_runs} detection. *)

type t
(** Mutable hub run table bound to one [consoles.json] path. *)

val create :
  config_path:string -> ?runs_dir:string -> ?listen:string -> unit -> t
(** Creates an empty run manager for [config_path], [runs_dir] (default
    {!Run_record.default_runs_dir}), and optional [listen] address forwarded to
    [--watch] runs. *)

val config_path : t -> string
(** Returns the [consoles.json] path configured on the manager. *)

val runs_dir : t -> string
(** Returns the runs directory used for [RESULTS.tsv] history lookups. *)

val claims_root : t -> string
(** [<runs dir>/.consoles]: where the hub's children take their claims and the
    hub reads them. *)

val listen : t -> string option
(** The address the hub listens on, given to the runs and sessions it starts so
    their watch pages are reachable as the hub is. *)

val start_background :
  t -> string list -> env:string list -> out:string -> (int, string) result
(** Starts [gamepilot ARGS] in the background with [env] added to the hub's own
    (and its runs folder), its output to the file [out]; its pid. Reaped by
    {!reap_all} or {!child_running}, never waited for. *)

val child_running : int -> bool
(** Whether a child the hub started in the background still runs (reaping it if
    it ended). *)

val claim : t -> Console_config.console -> Console_claim.Claim.state
(** The console's claim, under [<runs dir>/.consoles], where the hub's runs and
    [gamepilot stop] keep it. *)

val reap_all : t -> unit
(** Drains stdout/stderr pipes and reaps any exited child processes. *)

val detect_external : unit -> External_runs.t list
(** Scans the host process table for external [gamepilot] / [gamepilot_daemon]
    runs and resolves their watch URLs from daemon registries. *)

val active_for_console :
  t -> External_runs.t list -> Console_config.console -> Yojson.Safe.t option
(** Returns the active run JSON for a console (hub-launched or external), if
    any. *)

val all_runs_json : t -> Yojson.Safe.t
(** JSON payload for [GET /api/runs], combining hub runs and detected external
    runs. *)

val spawn :
  t ->
  admit:(Console_config.t -> string list -> (string list, int * string) result) ->
  Ui_api.launch_request ->
  (Yojson.Safe.t, int * string) result
(** Launches [gamepilot run ...] ({!spawn_argv}) once the console is free (no
    claim, no other run, {!Console_occupant.check_free}) and the program's
    options are valid. [Error (http_code, msg)] on conflict (a held claim: 409
    naming its holder), bad input or [admit]'s refusal. *)

val spawn_argv :
  t ->
  console_id:string ->
  build:
    (gamepilot:string ->
    console:Console_config.console ->
    (string * string list, string) result) ->
  admit:(Console_config.t -> string list -> (string list, int * string) result) ->
  (Yojson.Safe.t, int * string) result
(** Checks that [console_id] exists and is free, gets [(label, argv)] from
    [build] and the run's added environment from [admit consoles argv]
    (Run_gate.admit; its [Error] is the answer), and spawns the child, tracked
    in the run table, with {!Run_gate.inherited_env} beside it. *)

val stop : t -> string -> (Yojson.Safe.t, int * string) result
(** Sends [SIGTERM] to a hub-launched run and any child [gamepilot_daemon]
    holding its console's serial/mGBA port so the console is freed immediately.
*)

val stop_console :
  t -> string -> force:bool -> (Yojson.Safe.t, int * string) result
(** Stops what holds a console, whoever started it:
    [gamepilot stop --console ID [--force]] in the background (the holder's
    grace and forcing take up to 15 s), as the OS user. [Error (404, _)] when
    the console is free. *)
