(** The SV AutoStory checkpoint runner. The opening action comes from
    PokemonSV_AutoStory_Segment_00.cpp; the [new_game] game action plays
    {!New_game}'s choices, its args with the run's options over them; the
    [change_settings] game action saves and sets the options as checkpoint 001
    ({!Change_settings}); the [map_tutorial] game action plays checkpoint 002
    ({!Map_tutorial}); the [pick_starter] game action plays checkpoint 003
    ({!Pick_starter}); SV's [walk], [mash_until_overworld] and [open_menu]
    events, and the engine's [talk], play {!Sv_walk.Walk_and_talk}'s steps, as
    checkpoints 004 to 006 are written.

    How the player travels (on foot or riding Koraidon or Miraidon) is tracked
    from event to event, not read: a checkpoint starts on foot, each walk gets
    into its [by] and says how it ends, a fly lands on foot, a [dismount] event
    gets off a ride no walk started (01.20-treasure-hunt's first mount), and the
    checkpoint's last walk ends on foot. So every checkpoint ends, and its end
    save is made, on foot (user, 2026-12-05), and the next one starts so.
    Console A, 2026-12-05, Scarlet (zh-Hant) and Violet (en): a fly lands on
    foot (the main menu's ride row read dark right after a fly, in both games,
    {!Sv_readers.Ride_indicator}); flies started riding were not tried. That a
    save made while riding loads on foot is not verified, and no checkpoint
    saves while mounted. The fork reads the travel instead from the main menu
    (PokemonSV_AutoStoryTools.cpp), which costs a menu open per check; its
    reader ({!Sv_readers.Ride_indicator}) is read only after an interrupt of a
    mounted walk, to mount again ({!Sv_walk.Travel_change.remount}). All input
    and reads use the current effect handler, including a scripted offline run.

    The game's save is [save] ({!Sv_actions.Live_tutorial_save} on the console):
    a plan's [save] event, which checkpoints 004 to 006 make first as the fork
    does, and the save the runner makes at a passing end with [save_end]; after
    00.00-new-game, which ends in the opening movie, it saves nothing at the
    end. The end save is not in the fork, whose next checkpoint saves first
    (PokemonSV_AutoStoryTools.cpp; each one here still does): an end saved by
    the run that reached it is kept even when the game is closed before the next
    checkpoint. There is no reload yet. *)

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
