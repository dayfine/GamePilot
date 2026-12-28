(** {!Sv_walk.Walk_and_talk_steps.game_steps}' [race_dodging] on the live effect
    handler: a batch of sticks raced with the battle menu, the ground's motion,
    the wild Pokémon, their "!" and "?" and the walkable ground read on each
    frame. They are placed on the ground by the tilt in its estimate.
    GamePilot's own. *)

val race :
  listeners:Sv_dodging.Frame_listener.t list ->
  picture:Wire.box ->
  screen_of:(Effects.measurements -> Sv_walk.Walk_and_talk_steps.screen) ->
  Wire.command list ->
  walk:Sv_dodging.Frame_listener.walk ->
  probes:Wire.probe_spec list ->
  started:(float -> unit) ->
  stop:
    (Sv_walk.Walk_and_talk_steps.raced_frame -> Sv_avoid.Seen_on_run.t -> bool) ->
  keep:(unit -> bool) option ->
  bool
(** [probes] are read on each frame too. [started] gets the daemon time as the
    sticks go out. [true] when [stop] ended the batch; [keep] then leaves the
    sticks as they are until the next race's. The [listeners] hear in their
    order, of a frame before [stop] does. *)
