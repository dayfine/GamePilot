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
  wild_battle:Sv_actions.Wild_battle_choice.t ->
  Live_overworld.templates ->
  (Walk_and_talk.game_steps -> (unit, Engine_run.Failure.cause) result) ->
  (unit, Engine_run.Failure.cause) result
(** [run ~picture ~log ~wild_battle t play] plays one event's step with the game
    picture at [picture], its probes subscribed unless held already
    ({!holding_probes}), and wild battles fought or fled as [wild_battle] says.
*)
