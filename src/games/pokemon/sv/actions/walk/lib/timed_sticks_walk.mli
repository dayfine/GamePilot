(** How a walk's ["timed_sticks"] go out, by what the walk says of wild Pokémon:
    blind in one batch, raced against a battle's menu ({!Timed_sticks}), or
    turned around the Pokémon in view and off walls and ledges
    ({!Dodge_sticks}). The recorded sequence is the fork's
    (PokemonSV_AutoStory_Segment_30.cpp); the races are GamePilot's own. *)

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
(** The moves back to back: blind with [Fight None], else a battle met as [wild]
    says. [dodge_pokemon] steers them with [Flee_and_go] alone; a fall is then
    [leg_fell]. [no_dialog] fails them, [unexpected_dialog], on a dialog: any
    frame's when steered, else one found after a battle's cut. [stick_refused]
    for a stick the daemon would refuse. *)
