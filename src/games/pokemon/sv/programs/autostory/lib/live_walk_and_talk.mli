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

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  (Walk_and_talk.game_steps -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [run ~picture ~log t play] plays one event's step with the game picture at
    [picture], its probes subscribed unless held already ({!holding_probes}). *)

val end_save :
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** The checkpoint's end save ({!Sv_actions.Live_tutorial_save}); when it fails,
    a wild battle that started after the last walk is ended
    ({!Walk_wild_battle.clear}) and the save tried once more. *)
