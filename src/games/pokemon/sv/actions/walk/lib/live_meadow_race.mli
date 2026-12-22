(** Live daemon probe wiring for Area Zero meadow races ({!Dodge_sticks}):
    subscribes battle menu, wild Pokémon, alert/curious marks, optional followed
    landmark, SIFT keyframes, ground lanes, corridor surface edges, and visual
    stall detection. GamePilot's own. *)

val race :
  picture:Wire.box ->
  log:(string -> unit) ->
  screen_of:(Effects.measurements -> Walk_and_talk_steps.screen) ->
  ?started:(float -> unit) ->
  ?follow:Camera_aim.landmark ->
  ?keyframe:Sv_rules.Keyframe_gate.t ->
  ?corridor:Sv_rules.Walk_args.corridor_surface ->
  ?corridor_state:Live_corridor.state ->
  ?stalled:int option ref ->
  ?far_band:Sv_readers.Gray_pgm.t option ref ->
  ground:bool ->
  Wire.command list ->
  stop:(Walk_and_talk_steps.raced_frame -> Dodge_sticks.seen -> bool) ->
  bool
(** Hold the meadow probes for [cs] and stop when [stop] or a confirmed corridor
    stall fires. *)
