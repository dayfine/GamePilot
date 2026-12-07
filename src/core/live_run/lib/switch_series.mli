(** Shared Switch-only series plumbing over {!Series_daemons}, {!Daemon_run},
    {!Watch_report}, {!Switch.Initial_screen}, {!Switch.Console_park}, and
    {!Switch.Game_entry}. Games supply their own attempt logic, plan watch
    report constructor, optional title-screen save loader (for multi-trial
    verification), and outcome type; this module owns daemon lifecycle,
    initial-screen gating, in-game save reloads, session guarding, failure
    capture, and run summary formatting. *)

type reload_save =
  log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** Reloads the game's in-game save on the Switch before a trial runs. *)

type reload_game_steps = {
  park_and_close : unit -> (unit, string) result;
      (** Return to Switch HOME and close the running game. *)
  start_game : unit -> (unit, string) result;
      (** Relaunch the game from Switch HOME until its launch black screen. *)
  enter_save : unit -> (unit, string) result;
      (** Navigate the game's title screen to load the in-game save. *)
}
(** The three game steps of {!reload_game_save}, exposed for testing. *)

val run_reload_steps :
  log:(string -> unit) -> reload_game_steps -> (unit, string) result
(** Runs {!reload_game_steps} in order ([park_and_close], [start_game],
    [enter_save]), stopping at the first error. *)

type check_game =
  log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** Checks that the console runs the game the run is for
    ({!Switch.Running_game}), leaving it in the game. *)

val reload_game_save :
  ?tile:Switch.Home_screen.tile_color ->
  ?game_slot:int ->
  ?user_slot:int ->
  reload_save ->
  reload_save
(** [reload_game_save ?tile ?game_slot ?user_slot enter_save] reloads a Switch
    game's in-game save: closes the game from HOME, starts it again (slots
    default to 0: the just-closed tile, the highlighted user) and runs the
    game's [enter_save] step from the title screen. *)

val ending_of :
  result_of:('o -> (unit, string * string) result) ->
  string ->
  'o ->
  string * Run_record.ending
(** Formats a run's summary line and {!Run_record.ending} via
    {!Series_daemons.format_ending} from [result_of outcome]. *)

val run_guarded :
  failed:(repeats:bool -> at:string -> reason:string -> 'o) ->
  already_at_start:bool ->
  log:(string -> unit) ->
  picture:Wire.box ->
  expectation:Switch.Initial_screen.expectation ->
  ?check_game:check_game ->
  ?reload_save:reload_save ->
  Watch_report.t ->
  (unit -> 'o) ->
  'o
(** Checks the console's initial screen, runs [reload_save] or [check_game] if
    given, then [body ()] inside {!Daemon_run.guard_session}. Ends [report] as
    failed when any of these fails or a stop is asked. *)

val run_attempt :
  daemons:Series_daemons.t ->
  runs_dir:string ->
  checkpoint_id:string ->
  ?mode:string ->
  n:int ->
  attempt:int ->
  ?banner_suffix:string ->
  already_at_start:bool ->
  expectation:Switch.Initial_screen.expectation ->
  ?check_game:check_game ->
  ?reload_save:reload_save ->
  create_report:(unit -> Watch_report.t) ->
  failed:(repeats:bool -> at:string -> reason:string -> 'o) ->
  result_of:('o -> (unit, string * string) result) ->
  (log:(string -> unit) -> backend:Wire.backend -> Watch_report.t -> 'o) ->
  'o
(** One attempt in its own run folder and daemon ([mode] defaults to
    ["testing"]): [body], given the daemon's [hello] backend, runs guarded by
    {!run_guarded}; a failure keeps the frame. *)

val run_series :
  daemon:string ->
  runs_dir:string ->
  backend:Daemon_process.backend ->
  viewport:string option ->
  ?program_flags:string list ->
  daemon_flags:string list ->
  port:int ->
  watch:Daemon_process.watch option ->
  close_game:bool ->
  ?mode:string ->
  info:Run_record.info ->
  checkpoints:string list ->
  (Series_daemons.t -> bool) ->
  int
(** Runs a series holding the console's claim ({!Console_hold.with_target}):
    [body daemons] says whether it passed. Returns the process exit code, 1 when
    another holder has the console. [mode] defaults to ["testing"]. *)
