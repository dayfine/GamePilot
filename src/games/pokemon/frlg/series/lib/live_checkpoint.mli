(** What one live run of a checkpoint is given (Checkpoint_live_run): the
    series' setup, the checkpoint, and how the run ended. *)

open Engine_run
open Pokemon_engine

type setup = {
  states : string;
  runs_dir : string;
  backend : Daemon_process.backend;
  common : Plan_command.flags;
  mode : Checkpoint_trials.mode;
  policy : Checkpoint_trials.policy;
  world : Frlg_overworld.Frlg_steps.world;
  save_after_pass : bool;
      (** Save in the game after a pass ([Game_save.save_game], by
          Checkpoints_series.Console_runs, not the runner's [save_end]).
          [--no-save-after-pass] turns it off. *)
  close_game : bool;
      (** On the Switch: return to HOME and close the running game after a
          passing series ([--close-game]). *)
  home_tile : Switch.Home_screen.tile_color option;
      (** The game's Switch HOME tile colour, for resuming from HOME before a
          Switch run ({!Switch.Initial_screen.check}). *)
  info : Run_record.info;  (** For each run's run.json. *)
  program_options : Run_options.t;
      (** --options, checked: for each run's game actions
          (Frlg_actions.Checkpoint_game.config). *)
  daemons : Series_daemons.t;
      (** Each run's daemon, its flags, port and watch page; the next run's
          daemon asks for the ports the last one bound, so the page keeps its
          URL across runs. *)
  from_event : (string * string option) option;
      (** --from-event and --to-event: a partial run (Engine_run.Event_range).
      *)
  retries : int option;
      (** --retries: each checkpoint's retries, in place of its plan's. *)
  max_rounds : int option;
      (** --max-rounds: a repeating checkpoint's rounds, in place of its plan's
          (testing a few rounds). *)
  console_id : string option;
      (** On the Switch, the configured console the series drives, whose RNG
          calibration its RNG actions use (Frlg_actions.Checkpoint_game.config);
          [None] on mGBA or a board no configured console has (refused up front
          when a checkpoint runs an RNG action: Run_command). *)
}

type checkpoint = {
  id : string;  (** The plan file's name, e.g. ["mg-04"]. *)
  options : Run_options.t;
      (** The run's [--options]: the setup's, or a catch copy's with [evolve]
          (Census_command.filter). *)
  plan : Plan.t;
  at : Pose.observed option;
      (** Known position before this checkpoint starts, carried from the
          previous passing checkpoint when chained. *)
  end_at : Pose.grid option;
  start_state : string;
      (** The save state it starts from on mGBA; on the Switch, the save the
          console has loaded. *)
  before : Postconditions.t option;
      (** What the checkpoint before it promised, if any: the start check's
          party. *)
  next_from_end : string option;
      (** The checkpoint after it, when it starts where this one ends. *)
  ropes : int;
      (** The Escape Ropes the bag must hold at its start
          (Escape_rope_need.until_free); 0 on an emulator, which has no check.
      *)
  partial : Frlg_checkpoints.Checkpoint_run.from_event option;
      (** A partial run's events; [start_state] is then its first event's kept
          state. *)
}

type outcome =
  | Passed of {
      goal : bool option;
      at : Pose.observed option;
      nothing_left : bool;
    }
      (** [goal]: whether a repeating checkpoint's goal holds after the run;
          [at]: reckoned ending position; [nothing_left]: a [pokedex_caught]
          skip held during the run. *)
  | Failed of { at : string; reason : string; repeats : bool }

val failed : Daemon_run.failed -> outcome
(** A failure the shared runner reports (Live_run.Daemon_run). *)

val trial : outcome -> Checkpoint_trials.run
(** The outcome as the trials policy counts it. *)

val of_failure : Failure.t -> outcome
(** A failed event: at ["#N event_id"], its reason, whether it repeats. *)

val partial_range : checkpoint -> Event_range.t option
(** A partial run's events, [None] for a whole run. *)

val events : checkpoint -> (string * string) option
(** A partial run's first and last event, as run.json gives them. *)

val last_passing_end : ('a * outcome) list -> Pose.observed option
(** Where the last of the passing runs ended: [None] when none passed or that
    end is unknown. *)

val carried_position :
  setup -> checkpoint -> ('a * outcome) list -> Pose.observed option
(** Ending position carried into the next checkpoint: the last passing run's
    position on the Switch, or on mGBA when uncapped and [keeps_end]. *)

val last_nothing_left : ('a * outcome) list -> bool
(** Whether the last round passed with [nothing_left = true]. *)

val decide_rounds :
  max_rounds:int ->
  grind_capped:bool ->
  ?nothing_left:bool ->
  Plan.repeat ->
  Engine_series.Round_trials.round list ->
  Engine_series.Round_trials.decision
(** What follows a repeating checkpoint's rounds so far. *)

val round_of : 'a * outcome -> Engine_series.Round_trials.round
(** One run's outcome as a {!Engine_series.Round_trials.round}. *)
