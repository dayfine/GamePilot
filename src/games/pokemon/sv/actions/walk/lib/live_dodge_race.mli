(** {!Walk_and_talk_steps.game_steps}' [race_dodging] on the live effect
    handler: a batch of sticks raced with the battle menu read on each frame,
    and the wild Pokémon, their "!" and "?" and the walkable ground, too slow
    for that, on a dozen a second. GamePilot's own. *)

val race :
  ?place_log:Live_place_log.t ->
  picture:Wire.box ->
  screen_of:(Effects.measurements -> Walk_and_talk_steps.screen) ->
  Wire.command list ->
  started:(float -> unit) ->
  stop:(Walk_and_talk_steps.raced_frame -> Dodge_sticks.seen -> bool) ->
  bool
(** [started] gets the daemon time as the sticks go out. [true] when [stop]
    ended the batch. [stop] is not shown a plain overworld frame that was not
    looked at: it would read as no Pokémon there. [place_log] logs the places
    read and changes nothing. *)
