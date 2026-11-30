(** Who attacks in a trainer battle fought on a walk
    ({!Frlg_overworld.Route_walk}'s [fight_trainer]), and with which moves: the
    party's moves read off the summaries before the walk ({!Party_summary}, as
    the battle cannot read them once it has started), each move's power and
    effect from FireRed's move data, and the choice
    ({!Pokemon_attack_choice.Attack_choice}) played by
    {!Trainer_battles.damage_script}. GamePilot's own: see
    {!Trainer_battles.damage_script} for where it differs from the fork. *)

val move_powers_file : string
(** [src/games/pokemon/frlg/assets/move_powers.txt], made from Packages'
    [BattleMoves.json] by
    [src/games/pokemon/frlg/assets/extract/extract_frlg_move_powers.py]. *)

val members :
  Room_policy.member list -> Pokemon_attack_choice.Attack_choice.member list
(** The party as read, by slot and moves; a member whose moves did not read
    knows none. *)

val choose :
  Pokemon_attack_choice.Move_powers.t ->
  Pokemon_attack_choice.Attack_choice.member list ->
  ( Pokemon_attack_choice.Attack_choice.plan,
    Pokemon_engine.Failure.cause )
  result
(** {!Pokemon_attack_choice.Attack_choice.choose}; fails as [no_damaging_move]
    naming each member's moves when no member can deal damage. *)

val read :
  log:(string -> unit) ->
  (Room_policy.member list, Pokemon_engine.Failure.cause) result
(** From the overworld: each member's moves, in one pass over the summaries,
    then back to the overworld. Fails as [no_party], [no_member_menu] or
    [no_summary]. *)

val plan :
  Room_policy.member list ->
  ( Pokemon_attack_choice.Attack_choice.plan,
    Pokemon_engine.Failure.cause )
  result
(** {!choose} on the move data loaded from {!move_powers_file}; fails as
    [no_move_data] (it repeats) when the file is missing or malformed. *)
