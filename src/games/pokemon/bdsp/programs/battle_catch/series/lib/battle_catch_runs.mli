(** [bdsp.battle_catch]'s checkpoint series on the Switch
    ({!Bdsp_checkpoint_series.Checkpoint_series}), dispatching
    {!Bdsp_rules.Action.Save_game} and {!Bdsp_rules.Action.Battle_catch} to
    {!Bdsp_battle_catch.Battle_catch.run} with the medicine and ball icon
    templates read from the repo ({!Bdsp_readers.Medicine_list.icon_assets},
    {!Bdsp_readers.Ball_carousel.icon_assets}). *)

val catch_result :
  log:(string -> unit) ->
  (Pokemon_catch.Catch_runner.outcome * string, string) result ->
  (unit, Engine_run.Failure.cause) result
(** The battle_catch event's result from
    {!Bdsp_battle_catch.Battle_catch.run_outcome}, its line logged: [Ok] only
    for {!Pokemon_catch.Catch_runner.Caught}, so a run is saved after only a
    catch. A fainted foe fails as ["foe_fainted"], anything else as
    ["battle_catch_paused"]; neither is retried ([repeats]). *)

val run_series :
  program:(string * string) list ->
  options:Run_options.t ->
  viewport:(string option, string) result ->
  string ->
  unit Run_flags.flags ->
  (int, string) result
(** [run_series ~program ~options ~viewport plan_dir flags]: runs
    [bdsp.battle_catch]'s checkpoint series via
    {!Bdsp_checkpoint_series.Checkpoint_series.run_series}; [program] is
    [run.json]'s program fields. *)
