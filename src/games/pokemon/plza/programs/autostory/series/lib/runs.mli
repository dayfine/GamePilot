(** plza.autostory's checkpoints on the Switch
    (Plza_checkpoint_series.Checkpoint_series), each attempt through
    Plza_autostory.Story_game: its start signature checked first, its end place
    the runner's to check. The series' first run starts where the console is,
    put there by hand; each later run of a checkpoint first goes back to the
    latest autosave (Plza_autostory.Game_reload), so a checkpoint whose start is
    no save is not run twice. The screen is kept awake with the right stick and
    woken before each attempt. *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** {!Plza_checkpoint_series.Checkpoint_series.run_series} with the story's
    attempts; [program] is run.json's program fields, [options] the program's
    checked options, for run.json and 00.00-new-game's choices over the plan's
    ({!Plza_autostory.New_game_options.of_run_options}). *)
