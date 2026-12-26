(** {!Walk_and_talk} on the live effect handler: its screens read on the frame
    with the minimap's N and the map's templates uploaded. *)

val holding_probes :
  picture:Wire.box -> Live_overworld.templates -> (unit -> 'a) -> 'a
(** [holding_probes ~picture t f] runs [f] with {!Walk_and_talk}'s probes and
    the tutorial save's ({!Sv_actions.Live_tutorial_save}: the Yes/No box too)
    subscribed ({!Effects.with_probes}), so the events [f] runs subscribe none
    of their own: a checkpoint of these events holds them from its first event
    to its last, as one step did before they were events, and waits for no new
    subscription between them. *)

type memory
(** What one checkpoint run's events keep from one to the next: where they last
    read the player on the minimap, when a walk last ran from a wild battle
    ({!Wild_battle_policy}), and whether a camera turn proved the minimap
    unlocked ({!Camera_turn}). *)

val memory : unit -> memory
(** An empty one, for one checkpoint run. *)

val run :
  ?memory:memory ->
  ?place_log:Live_place_log.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  (Walk_and_talk.game_steps -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [run ~picture ~log t play] plays one event's step with the game picture at
    [picture], its probes subscribed unless held already ({!holding_probes}).
    The run's events share [memory] ({!type-memory}) and [place_log], which logs
    where a dodging walk's pictures put the player. *)

val olive_roll :
  Walk_and_talk.game_steps ->
  picture:Wire.box ->
  name:string ->
  (unit, Engine_run.Failure.cause) result
(** Subscribes {!Sv_readers.Olive_detector.probes} and runs {!Olive_course.run}
    inside the Cortondo Olive Roll arena. *)

val end_save :
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** The checkpoint's end save ({!Sv_actions.Live_tutorial_save}); when it fails,
    a wild battle that started after the last walk is ended
    ({!Walk_wild_battle.clear}) and the save tried once more. *)
