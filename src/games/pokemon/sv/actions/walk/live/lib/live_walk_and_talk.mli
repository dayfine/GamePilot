(** {!Sv_walk.Walk_and_talk} on the live effect handler: its screens read on the
    frame with the minimap's N and the map's templates uploaded. *)

val holding_probes :
  picture:Wire.box -> Live_overworld.templates -> (unit -> 'a) -> 'a
(** [holding_probes ~picture t f] runs [f] with the probes of
    {!Sv_walk.Walk_and_talk} and {!Sv_actions.Live_tutorial_save} subscribed
    ({!Effects.with_probes}), so the events [f] runs subscribe none of their own
    and wait for no new subscription between them. *)

type memory
(** What one checkpoint run's events keep from one to the next: where they last
    read the player on the minimap, when a walk last ran from a wild battle
    ({!Sv_walk.Wild_battle_policy}), and whether a camera turn proved the
    minimap unlocked ({!Sv_walk.Camera_turn}). *)

val memory : unit -> memory
(** An empty one, for one checkpoint run. *)

val run :
  ?memory:memory ->
  ?listeners:Sv_dodging.Frame_listener.t list ->
  ?with_way:
    (route:string ->
    (Sv_dodging.Way_source.t ->
    estimate:Sv_place.Walk_estimate.t ref ->
    Sv_dodging.Way_source.stretch ->
    (unit, Engine_run.Failure.cause) result) ->
    (unit, Engine_run.Failure.cause) result) ->
  delays:Sv_motion.Loop_delays.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  (Sv_walk.Walk_and_talk.game_steps -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** Plays one event's step with the game picture at [picture], its probes
    subscribed unless held already ({!holding_probes}); a run's events share
    [memory]. The [listeners] hear of a dodging walk's frames. [with_way] is the
    step's own: without, no route. *)

val olive_roll :
  Sv_walk.Walk_and_talk.game_steps ->
  picture:Wire.box ->
  name:string ->
  (unit, Engine_run.Failure.cause) result
(** Subscribes {!Sv_readers.Olive_detector.probes} and runs
    {!Sv_walk.Olive_course.run} inside the Cortondo Olive Roll arena. *)

val end_save :
  delays:Sv_motion.Loop_delays.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** The checkpoint's end save ({!Sv_actions.Live_tutorial_save}); when it fails,
    a wild battle that started after the last walk is ended
    ({!Sv_walk.Walk_wild_battle.clear}) and the save tried once more. *)
