(** The selected checkpoints in order, each run until its policy decides
    (Engine_run.Checkpoint_trials), stopping at the first that does not pass; a
    repeating checkpoint round by round. Ported from the fork's run over a
    checkpoint range and its verification loop
    (Pokemon/AutoStory/Engine/Pokemon_StoryEngine.cpp and
    Pokemon_StoryVerifyRuns.cpp, frlg/lean; see Run_command). *)

val decide_rounds :
  max_rounds:int ->
  grind_capped:bool ->
  ?nothing_left:bool ->
  Pokemon_engine.Plan.repeat ->
  Engine_series.Round_trials.round list ->
  Engine_series.Round_trials.decision
(** What follows a repeating checkpoint's rounds so far: stops early as [Capped]
    when [rounds_are_enough] and [nothing_left] is [true], or after [max_rounds]
    passing rounds with [rounds_are_enough] or [grind_capped]. *)

val run :
  ?passed:(Run_record.t -> unit) ->
  ?options:Run_options.t list ->
  plan_dir:string ->
  Checkpoint_live_run.setup ->
  string list ->
  after:string option ->
  int
(** The checkpoints [ids] of the folder, [after] the id after the last (its plan
    declares the last one's end); the exit code. [passed] gets each passing
    checkpoint's last passing run (the box census reads its log); [options],
    each one's [--options] by position (else the setup's). *)
