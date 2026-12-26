(** How a walk's ["timed_sticks"] go out, by what the walk says of wild Pokémon:
    blind in one batch, raced against a battle's menu ({!Timed_sticks}), or
    turned around the Pokémon in view and from a rock ({!Dodge_sticks}). The
    recorded sequence is the fork's (PokemonSV_AutoStory_Segment_30.cpp); the
    races are GamePilot's own. *)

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
(** Blind with [Fight None], else a battle met as [wild] says. On foot any other
    [wild] than [Fight] steers round the Pokémon in view; riding, only with
    [dodge_pokemon]. [no_dialog]: [unexpected_dialog] for a dialog that stops
    them. [stick_refused]: a stick the daemon would refuse. *)

val push_dodging :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  by:Sv_rules.Walk_args.travel ->
  until:Sv_rules.Walk_args.until option ->
  wild:Sv_rules.Walk_args.wild ->
  (stick:float * float -> ms:int -> (unit, Engine_run.Failure.cause) result)
  option
(** One stick held for [ms] as {!play} holds a walk's that dodges; none for a
    walk that rides, or fights what it meets. *)

val asking :
  Walk_and_talk_steps.game_steps ->
  name:string ->
  wild:Sv_rules.Walk_args.wild ->
  Way_source.t ->
  Sv_rules.Walk_args.stick_move list ->
  (unit, Engine_run.Failure.cause) result
(** A walk on foot that asks this source its way as it runs, until a talk
    ({!Dodge_sticks.play}); it runs these moves until the first answer. Its plan
    has lowered the camera ({!Counted_tilt.lowered}). *)
