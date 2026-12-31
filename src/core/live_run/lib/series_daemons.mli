(** The daemons of a checkpoint series, one per run (Daemon_run), each logging
    into its run's folder. Each asks for the ports the one before it bound, so
    the watch page keeps its URL across the series' runs.

    The daemons know the series they serve, its runs' starts and ends and its
    end, which the watch page's series view needs and only the runner knows:
    each goes on to the series' record ({!Series_watch}). A game's series runner
    gives them here and nowhere else. *)

type series = {
  info : Run_record.info;  (** What each run's run.json says of the series. *)
  mode : string;
      (** The series' own mode (testing, verification), whatever its runs'. *)
  checkpoints : string list;  (** The selected checkpoints, in run order. *)
}
(** The series the daemons serve. *)

type t
(** The series, its daemon settings and the ports its last daemon bound. *)

val create :
  daemon:string ->
  target:Daemon_process.target ->
  flags:string list ->
  port:int ->
  watch:Daemon_process.watch option ->
  series ->
  t
(** The daemons of that series, none run yet. [daemon] is the daemon's path,
    [target] the console (its claim held by the caller, {!Console_hold}),
    [flags] the user's recording and keep-awake flags, [port] the program's port
    asked for (0: any). Writes the series' record. *)

val create_for_runs :
  daemon:string ->
  runs_dir:string ->
  target:Daemon_process.target ->
  viewport:string option ->
  ?program_flags:string list ->
  daemon_flags:string list ->
  port:int ->
  watch:Daemon_process.watch option ->
  series ->
  t
(** Builds a series' daemons from its run settings: prepends the backend's
    [--viewport] flags ({!Daemon_process.viewport_args}) and any [program_flags]
    before [daemon_flags], registers the watch page with the runs directory's
    hub ({!Watch_hub.for_runs_dir}), and delegates to {!create}. *)

val run_name :
  ?unit_name:string ->
  ?attempts:int ->
  id:string ->
  n:int ->
  attempt:int ->
  unit ->
  string
(** Formats a run's label: ["<id> <unit_name> <n>"] (default
    [unit_name = "run"]), with [" attempt <attempt>/<attempts>"] when [attempts]
    is given and [> 1], or [" attempt <attempt>"] when [attempts] is omitted and
    [attempt > 1]. *)

val format_ending :
  name:string ->
  ?suffix:string ->
  (unit, string * string) result ->
  string * Run_record.ending
(** Formats the ["PASS <name><suffix>"] or
    ["FAIL <name> at <at>: <reason><suffix>"] summary line and its matching
    {!Run_record.ending}. *)

val start_and_run :
  t ->
  ?attempt:int * int ->
  ?events:string * string ->
  runs_dir:string ->
  checkpoint:string ->
  mode:string ->
  n:int ->
  failed:(Daemon_run.failed -> 'o) ->
  ending:('o -> string * Run_record.ending) ->
  banner:string ->
  (log:(string -> unit) -> Run_record.t -> Wire.backend -> 'o) ->
  (Run_record.t * 'o, string) result
(** Starts a run folder via {!Run_record.start} (using [(series t).info]) and,
    on success, executes [body] inside {!run_in}, returning the created folder
    record and the body's outcome. *)

val series : t -> series
(** The series given to {!create}. *)

val with_daemon :
  t ->
  failed:(Daemon_run.failed -> 'o) ->
  Run_record.run ->
  n:int ->
  (Daemon_process.t -> 'o) ->
  'o
(** The body with a daemon started for run [n] of the checkpoint, logging in
    that run's folder and stopped after it whatever happens. When a stop was
    asked ({!Daemon_process.stop_asked}), no daemon starts: the run fails at
    ["stop"], repeating, so the series ends. *)

val run_in :
  t ->
  runs_dir:string ->
  failed:(Daemon_run.failed -> 'o) ->
  ending:('o -> string * Run_record.ending) ->
  banner:string ->
  Run_record.run ->
  n:int ->
  (log:(string -> unit) -> Wire.backend -> 'o) ->
  'o
(** [run_in t ~runs_dir ~failed ~ending ~banner run ~n body] opens the run's
    log, writes [banner], runs [body ~log] either attached to the console's
    watch session ({!Daemon_run.run_attached}) or in a per-run daemon
    ({!with_daemon}), closes the log, and finishes via {!finish}. *)

val finish :
  t ->
  runs_dir:string ->
  Run_record.run ->
  summary:string ->
  Run_record.ending ->
  unit
(** The run ended: {!Daemon_run.finish}, the series' runner calling this in its
    place, then the series' record ({!Series_watch.run_ended}). *)

val finished : t -> passed:bool -> unit
(** The series ended, [passed] as its policy decided (not by its last run). The
    series' record says so ({!Series_watch.finished}). *)

(** What post-series [--close-game] should do once a series finishes. *)
type close_game_action =
  | Close_game
      (** [--close-game] was given on a passing Switch series: return to HOME
          and close the running game. *)
  | Skip_failed_run
      (** [--close-game] was given on a Switch series that did not pass: skip so
          the console keeps its failure state for debugging. *)
  | No_close
      (** [--close-game] was not given, or the backend is not a Switch. *)

val close_game_action :
  close_game:bool ->
  backend:Daemon_process.backend ->
  passed:bool ->
  close_game_action
(** Decides whether to close the running Switch game after a series finishes. *)

val close_game_after_pass :
  t ->
  close_game:bool ->
  ?tile:Switch.Home_screen.tile_color ->
  passed:bool ->
  unit ->
  bool
(** When [--close-game] is set on a passing Switch series, closes the running
    game from HOME ({!Switch.Console_park.park_and_close}) on the attached
    console session (or a short-lived daemon). [false] only on failure. *)

val finish_series :
  t ->
  close_game:bool ->
  ?tile:Switch.Home_screen.tile_color ->
  passed:bool ->
  unit ->
  int
(** Marks the series finished ({!finished}), runs post-series [--close-game]
    handling ({!close_game_after_pass}), and returns the process exit code ([0]
    when [passed] and closing succeeded or was not needed, [1] otherwise). *)
