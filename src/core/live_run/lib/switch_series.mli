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
    game's in-game save by closing the game from HOME
    ({!Switch.Console_park.park_and_close}), relaunching it
    ({!Switch.Game_entry.start_game}, defaulting to [game_slot = 0] and
    [user_slot = 0] for the just-closed tile and highlighted user), and running
    the game's [enter_save] step from the title screen. *)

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
(** Checks the console's initial screen
    ({!Switch.Initial_screen.In_game_or_home} when [reload_save] is given, else
    {!Switch.Initial_screen.check_unless_chained}), runs [reload_save] if given,
    else [check_game] if given and not [already_at_start] (a reload relaunches
    the game just closed, which a first attempt checked), then runs [body ()]
    inside {!Daemon_run.guard_session}. Ends [report] as failed (at ["start"]
    for [check_game]) on initial-screen mismatch, the wrong game, reload error,
    stop request, or raised exception. *)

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
(** Starts a run folder and daemon via {!Series_daemons.start_and_run} ([mode]
    defaults to ["testing"]), runs [body] guarded by {!run_guarded} (with
    optional [check_game] or [reload_save] before the attempt) using the
    daemon's [hello] backend (the picture's place in the frame is its
    [viewport]; readers that scale to game pixels use its sizes), captures a
    failure frame on error ({!Daemon_run.save_failure} with
    [~save_states:false]), and formats the run's ending via {!ending_of}. *)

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
(** Takes the console's claim for the series ({!Console_hold.with_target}; exit
    code 1, saying who holds it, when another holder has it), creates
    {!Series_daemons.t} via {!Series_daemons.create_for_runs} ([mode] defaults
    to ["testing"]), runs [body daemons] to get whether the series passed, and
    finishes via {!Series_daemons.finish_series}, returning the process exit
    code. *)
