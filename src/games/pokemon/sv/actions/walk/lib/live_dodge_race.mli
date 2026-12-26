(** {!Walk_and_talk_steps.game_steps}' [race_dodging] on the live effect
    handler: a batch of sticks raced with the battle menu and the ground's
    motion read on each frame, and the wild Pokémon, their "!" and "?" and the
    walkable ground, too slow for that, on three a second. GamePilot's own. *)

val race :
  ?place_log:Live_place_log.t ->
  picture:Wire.box ->
  screen_of:(Effects.measurements -> Walk_and_talk_steps.screen) ->
  Wire.command list ->
  started:(float -> unit) ->
  stop:(Walk_and_talk_steps.raced_frame -> Dodge_sticks.seen -> bool) ->
  keep:(unit -> bool) option ->
  bool
(** [started] gets the daemon time as the sticks go out. [true] when [stop]
    ended the batch; a stop on which [keep] holds leaves the sticks as they are
    until the next race's take their place. [place_log] logs the places read and
    changes nothing. *)
