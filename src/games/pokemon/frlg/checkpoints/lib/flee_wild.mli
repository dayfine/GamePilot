(** Running from a wild battle that interrupts a walk:
    {!Pokemon_battle.Wild_flee} on the screen ({!Frlg_battle.Battle_steps}),
    then the talk settle until the overworld is quiet and in control. The
    battle's probes ({!Frlg_battle.Battle_look.probes}) are subscribed for the
    flee only. *)

val flee :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** [Error] when the battle is not fled (a trainer's battle, no escape, a screen
    the flee has no answer for) or the overworld never comes back: the walk
    can't go on. *)
