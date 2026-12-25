(** [gamepilot run PROGRAM|DIR/PLANS]: the checkpoint dev loop over FRLG's plans
    (the Pokémon grid rules), or its pre-flight. Each checkpoint runs from its
    start state as many times as the mode's policy says, each run with its own
    daemon and run folder (Checkpoint_series), going on only after it passed.
    See the implementation's header for the flags. *)

type program = {
  fields : string -> (string * string) list;
  viewport : (string option, string) result;
  home_tile : Switch.Home_screen.tile_color option;
  options : Run_options.t;
}
(** What the registry says of the program: run.json's program fields for a plan
    folder, the Switch daemons' --viewport, the game's HOME tile colour when
    known, and the --options given, checked against its declaration
    (Program_registry.check_options). *)

val console_id :
  ?consoles:Console_config.t ->
  plan_dir:string ->
  from_id:string ->
  to_id:string ->
  Daemon_process.backend ->
  (string option, string) result
(** On the Switch, the configured console (from [consoles], default
    [consoles.json]) whose controller board the series drives, by [--console] or
    [--serial]: its RNG calibration is used. [Error] when none has the board and
    the range runs an RNG action; [Ok None] on mGBA. *)

val check_letter :
  ?route:string option ->
  ?log:(string -> unit) ->
  options:Run_options.t ->
  plan_dir:string ->
  from_id:string ->
  to_id:string ->
  unit ->
  (unit, string) result
(** {!Frlg_actions.Unown_hunt.check_plans} over the range's plans: a run and its
    pre-flight refuse a letter its chamber does not have. *)

val run_grid :
  program:program -> string -> Pokemon_flags.flags -> (int, string) result
(** The plan folder's pre-flight (--preflight) or its series; the exit code. *)
