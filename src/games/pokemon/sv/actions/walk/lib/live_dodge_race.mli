(** {!Walk_and_talk_steps.game_steps}' [race_dodging] on the live effect
    handler: a batch of sticks raced with the battle menu, the wild Pokémon,
    their "!" and "?" and the walkable ground read on each frame. GamePilot's
    own. *)

val race :
  picture:Wire.box ->
  screen_of:(Effects.measurements -> Walk_and_talk_steps.screen) ->
  Wire.command list ->
  started:(float -> unit) ->
  stop:(Walk_and_talk_steps.raced_frame -> Dodge_sticks.seen -> bool) ->
  bool
(** Holds the readers' probes for the batch alone. [started] gets the daemon
    time once they are set up, as the sticks go out. [true] when [stop] ended
    the batch, [false] when it ran out. *)
