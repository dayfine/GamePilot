(** The SV AutoStory checkpoint runner. The opening action comes from
    PokemonSV_AutoStory_Segment_00.cpp; the [new_game] game action plays
    {!New_game}'s choices, its args with the run's options over them; the
    [change_settings] game action saves and sets the options as checkpoint 001
    ({!Change_settings}); the [map_tutorial] game action plays checkpoint 002
    ({!Map_tutorial}); the [pick_starter] game action plays checkpoint 003
    ({!Pick_starter}); the [nemona_battle] and [mom_sandwich] game actions play
    checkpoints 004 and 005 ({!Walk_and_talk}). All input and reads use the
    current effect handler, including a scripted offline run.

    The game's save is [save] ({!Live_tutorial_save} on the console), which the
    runner makes at a passing end with [save_end]; after 00.00-new-game, which
    ends in the opening movie, it saves nothing. Not in the fork, whose next
    checkpoint saves first (PokemonSV_AutoStoryTools.cpp; each one here still
    does): an end saved by the run that reached it is kept even when the game is
    closed before the next checkpoint. There is no reload yet. *)

val run :
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  ?save_end:bool ->
  log:(string -> unit) ->
  backend:Wire.backend ->
  l_stick_png:string ->
  options:Run_options.t ->
  new_game:
    (Sv_actions.New_game_choices.t -> (unit, Engine_run.Failure.cause) result) ->
  change_settings:(unit -> (unit, Engine_run.Failure.cause) result) ->
  map_tutorial:(unit -> (unit, Engine_run.Failure.cause) result) ->
  pick_starter:(unit -> (unit, Engine_run.Failure.cause) result) ->
  walk_and_talk:(Walk_and_talk.route -> (unit, Engine_run.Failure.cause) result) ->
  save:(unit -> (unit, Engine_run.Failure.cause) result) ->
  Sv_engine.Plan.checkpoint ->
  (unit, Sv_engine.Failure.t) result
(** Run a decoded checkpoint with its game actions in plan order. *)
