(** PLZA's AutoStory as a game of the checkpoint engine ({!Plza_engine}): each
    plan event runs through its handler over {!Plza_story.Steps}, as the fork's
    action table (PokemonLZA_AutoStoryActionTable.cpp) runs its actions; an
    action with no handler fails [no_handler]. [skip_if] flags are read from the
    screen ({!Resume_flags}). PLZA reads no position and saves only by autosave:
    [save] does nothing, and [reload] is the caller's. *)

val walk_only : string -> bool
(** Whether a checkpoint's runs are walked: its id is before ["03.04"]. *)

val make :
  ?options:New_game_options.t ->
  ?starter:Plza_story.Starter.t ->
  ?new_game:(Plza_story.New_game_choices.t -> Plza_story.Steps.outcome) ->
  Plza_story.Steps.game_steps ->
  checkpoint:Plza_engine.Plan.checkpoint ->
  reload:(unit -> (unit, Engine_run.Failure.cause) result) ->
  Plza_engine.Game.t
(** The handlers for one checkpoint's run. [new_game] plays 00.00-new-game's
    choices with [options] over the plan's (absent, it fails [no_handler]); a
    [to_starter] walk aims at [starter] (Chikorita by default). With a story
    battle ahead, walks and scenes jump to it on its HUD ({!Battle_jump}). *)

val run_watched :
  ?end_state:
    Plza_rules.Postconditions.t
    * (Plza_rules.Postconditions.t -> Plza_rules.Postconditions.reads) ->
  ?save_end:bool ->
  mode:string ->
  Watch_report.t ->
  Plza_engine.Game.t ->
  Plza_engine.Plan.checkpoint ->
  (unit, Plza_engine.Failure.t) result
(** The checkpoint through the runner, shown on the watch page
    ({!Plza_engine.Plan_watch}). [end_state] is its end and reader
    ({!Start_signature.promised_end}): the runner skips a checkpoint already
    there and checks it after the last event. [save_end] saves a passing end. *)
