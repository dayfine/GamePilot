(** The SV AutoStory checkpoint runner: a checkpoint's events as the fork's
    PokemonSV_AutoStory segments play them ({!New_game}, {!Change_settings},
    {!Map_tutorial}, {!Pick_starter}, and walks, talks and menus through
    {!Sv_walk.Walk_and_talk}). How the player travels is tracked from event to
    event and read on the main menu before a Plus, or after a ride and another
    event ({!Sv_walk.Travel_change}); each checkpoint starts and ends on foot.
    The game's save ({!Sv_actions.Live_tutorial_save}) is a plan's [save] event,
    and the end of a passing run with [save_end]. *)

val walks_and_talks : Sv_engine.Plan.checkpoint -> bool
(** Whether any of the checkpoint's events plays a {!Sv_walk.Walk_and_talk}
    step, whose probes (the save's among them) a live run then holds for the
    whole checkpoint ({!Sv_walk.Live_walk_and_talk.holding_probes}). A [save]
    alone does not: a checkpoint of a save and other steps keeps no walk probes
    held. *)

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
  ?rescue_legendary:(unit -> (unit, Engine_run.Failure.cause) result) ->
  walk_and_talk:
    ((Sv_walk.Walk_and_talk.game_steps ->
     (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result) ->
  save:(unit -> (unit, Engine_run.Failure.cause) result) ->
  Sv_engine.Plan.checkpoint ->
  (unit, Sv_engine.Failure.t) result
(** Run a decoded checkpoint with its game actions in plan order. *)
