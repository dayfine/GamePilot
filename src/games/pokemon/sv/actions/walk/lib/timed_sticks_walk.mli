(** How a walk's ["timed_sticks"] go out, by what the walk says of wild Pokémon:
    blind in one batch, raced against a battle's menu ({!Timed_sticks}), or
    turned around the Pokémon in view ({!Dodge_sticks}). *)

val play :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  no_dialog:bool ->
  dodge_pokemon:bool ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** The moves back to back as recorded (the fork's timed sequence under one
    run_until). [Fight None] sends them blind; any other [wild] watches for a
    battle and meets it as [wild] says. [dodge_pokemon] turns them only with
    [Flee_and_go]. With [no_dialog] a dialog that cuts them fails them,
    [unexpected_dialog]. *)
