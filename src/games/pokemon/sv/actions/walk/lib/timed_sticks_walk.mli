(** How a walk's ["timed_sticks"] go out, by what the walk says of wild battles:
    blind in one batch, raced against the battle menu ({!Timed_sticks}), or
    turned around the Pokémon in view ({!Dodge_sticks}). *)

val play :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  dodge_pokemon:bool ->
  ?lanes:bool ->
  ?rim:float ->
  ?no_dialog:bool ->
  ?follow:Camera_aim.landmark ->
  ?arrive_x_px:int ->
  ?keyframe:Sv_rules.Keyframe_gate.t ->
  ?steer:Sv_rules.Keyframe_steer.t ->
  ?corridor:Sv_rules.Walk_args.corridor_surface ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves back to back as recorded (the fork's timed sequence under one
    run_until), raced against a wild battle's menu when the walk names a
    [wild_move] or [wild]. With [no_dialog] a dialog cutting them fails them,
    [unexpected_dialog]; [keyframe] and [steer] as {!Dodge_sticks.play}. *)
