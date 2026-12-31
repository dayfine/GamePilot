(** [gamepilot run]'s flags, whatever the game: their record, defaults and
    parsing. Each game's series runner reads them; a game's own flags (['game],
    e.g. Pokemon_flags.series) ride along, parsed by the game's hooks
    ({!game_flags}). *)

open Engine_run

type 'game flags = {
  from_id : string option;
  to_id : string option;
  mode : Checkpoint_trials.mode option;
  runs : int option;
  retries : int option;
      (** [--retries N]: retries per trial on top of the first attempt
          (overrides a plan's [retries] when given; must be [>= 0]). *)
  states : string;
  runs_dir : string;
  daemon : string;
  mgba_port : int;
  backend : string;  (** mgba or switch *)
  serial : string option;
  capture : string option;
  capture_fourcc : string option;
      (** Optional 4-character pixel format passed as [--capture-fourcc]. *)
  replay : string option;  (** A recorded video for a dry run (fake board). *)
  save_after_pass : bool;
      (** Save in the game at a passing checkpoint's end, in its run
          ([--save-after-pass], the default; [--no-save-after-pass]): the
          runner's [save_end] (Engine_run.Runner), or a game's own steps where
          it saves another way. *)
  close_game : bool;
      (** Switch: return to HOME and close the running game after a passing
          series ([--close-game]); false by default. Failed runs keep the
          console state for debugging. *)
  keep_session : bool;
      (** Switch: attach to an existing watch session even if its daemon binary
          is older than [--daemon] ([--keep-session]); false by default. *)
  preflight : bool;
  max_rounds : int option;  (** A repeating checkpoint's rounds, at most. *)
  from_event : string option;
      (** mGBA, testing: run from this event's kept state
          (Engine_run.Event_range). *)
  to_event : string option;  (** ... to this event (else the last). *)
  port : int;  (** The program's port; 0: any free one. *)
  watch : Daemon_process.watch option;
  viewport : string option;
      (** --viewport V: the Switch daemons' game picture; only for a plan folder
          no program registers, else it must match the program's
          (Program_registry.check_viewport). *)
  daemon_flags : string list;
      (** --record, --no-record, --record-every-ms N, --record-width W,
          --keepawake N, --speed S: passed to each run's daemon. *)
  options : (string * string) list;
      (** --options KEY=VALUE, one pair each, repeatable: the program's own
          choices in the order given; [[]] when none. The program's registry
          entry declares the keys it takes (Program_registry.check_options). *)
  game : 'game;  (** The game's own flags. *)
}

(** Result of parsing a game-specific flag that takes a value. *)
type 'game valued_flag =
  | Not_game_flag  (** The flag is not one of this game's valued flags. *)
  | Bad_value of string
      (** The flag belongs to this game, but its value is invalid. *)
  | Parsed of 'game  (** Parsed flag applied to the game's flag state. *)

type 'game game_flags = {
  game_defaults : 'game;
  game_switch : 'game -> string -> 'game option;
  game_valued : 'game -> string -> string -> 'game valued_flag;
}
(** How a game's own flags parse: their defaults, a flag without a value
    ([None]: not the game's), and a flag with its value. *)

val defaults : 'game game_flags -> 'game flags
(** $GAMEPILOT_STATES and $GAMEPILOT_RUNS (else {!Repo_io.Repo_files.data_dir}),
    the daemon's build, mGBA's bridge port, no watch page yet (parse turns it on
    for a live Switch run), any free program port, saving after a pass on the
    Switch, and the game's defaults. *)

val parse :
  'game game_flags -> 'game flags -> string list -> ('game flags, string) result
(** The flags given over [flags], the game's through its hooks; [Error] on an
    unknown flag or a bad value. A live Switch run (no --replay, no --preflight)
    gets the watch page unless --no-watch; --watch-port and --listen imply
    --watch. *)

val required : string -> 'a option -> ('a, string) result
(** The flag's value; ["NAME is required"] without it. *)

val daemon_backend :
  'game flags ->
  Checkpoint_trials.mode ->
  (Daemon_process.backend, string) result
(** The daemon's backend from the flags: mGBA, the Switch on --serial and
    --capture (testing or verification mode), or a dry run on --replay alone
    (testing mode only). *)

val no_game_flags : unit game_flags
(** Hooks for a game with no extra command-line flags of its own. *)

val parse_no_game_flags : string list -> (unit flags, string) result
(** Parses [args] over {!defaults} using {!no_game_flags}. *)

val require_whole_checkpoint :
  game:string -> 'game flags -> (Checkpoint_trials.mode, string) result
(** Refuses flags unsupported by a whole-checkpoint runner ([--preflight],
    [--from-event], [--to-event], [--max-rounds]), naming [game] in the error,
    and returns the selected {!Engine_run.Checkpoint_trials.mode} (defaulting to
    {!Engine_run.Checkpoint_trials.Testing} when [--mode] is omitted). *)

val require_testing_only : game:string -> 'game flags -> (unit, string) result
(** Refuses flags unsupported by a testing-only whole-checkpoint runner
    ([--mode] other than [testing], [--preflight], [--from-event], [--to-event],
    [--max-rounds]), naming [game] in the error. *)

val require_switch :
  game:string -> Daemon_process.backend -> (unit, string) result
(** Refuses non-Switch backends, naming [game] in the error. *)

val run_info :
  ?kind:Run_record.kind ->
  program:(string * string) list ->
  from_id:string ->
  to_id:string ->
  options:Run_options.t ->
  'game flags ->
  Run_record.info
(** Builds {!Run_record.info} for [run.json] from the parsed flags and program
    metadata ([kind] defaults to {!Run_record.Checkpoints}). *)
