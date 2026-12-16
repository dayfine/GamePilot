(** How a walk's ["timed_sticks"] go out, by what the walk says of wild battles:
    blind in one batch, raced against the battle menu ({!Timed_sticks}), or
    turned around the Pokémon in view ({!Berth_sticks}). *)

val play :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  wide_berth:bool ->
  ?lanes:bool ->
  ?rim:float ->
  ?no_dialog:bool ->
  ?follow:Camera_aim.landmark ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves back to back as recorded, with no rest and no read between (the
    fork's timed sequence under one run_until). Only a walk that names a
    [wild_move] or a [wild] races them against a wild battle's menu. With
    [no_dialog] (flee_and_go only) a dialog that cuts the moves fails them,
    [unexpected_dialog]: on open ground it is a fall's warp back. *)
