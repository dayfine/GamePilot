(** Who attacks in a trainer battle fought on a walk
    ({!Frlg_overworld.Route_walk}'s [fight_trainer]), and with which moves: the
    party's moves read off the summaries before the walk ({!Party_summary}, as
    the battle cannot read them once it has started), each move's power and
    effect from FireRed's move data, and the choice
    ({!Frlg_battle.Attack_choice}) played by {!Trainer_battles.damage_script}.
    GamePilot's own: see {!Trainer_battles.damage_script} for where it differs
    from the fork. *)

val move_powers_file : string
(** [src/games/pokemon/frlg/assets/move_powers.txt], made from Packages'
    [BattleMoves.json] by
    [src/games/pokemon/frlg/assets/extract/extract_frlg_move_powers.py]. *)

val move_powers :
  (Frlg_battle.Move_powers.t, Pokemon_engine.Failure.cause) result Lazy.t
(** {!move_powers_file}, read once; [no_move_data] when it does not read. *)

val members : Room_policy.member list -> Frlg_battle.Attack_choice.member list
(** The party as read, by slot and moves; a member whose moves did not read
    knows none. *)

val choose :
  Frlg_battle.Move_powers.t ->
  Frlg_battle.Attack_choice.member list ->
  (Frlg_battle.Attack_choice.plan, Pokemon_engine.Failure.cause) result
(** {!Frlg_battle.Attack_choice.choose}; fails as [no_damaging_move] naming each
    member's moves when no member can deal damage. *)

val read :
  log:(string -> unit) ->
  (Room_policy.member list, Pokemon_engine.Failure.cause) result
(** From the overworld: each member's moves, in one pass over the summaries,
    then back to the overworld. Fails as [no_party], [no_member_menu] or
    [no_summary]. *)

val read_with_kept :
  log:(string -> unit) ->
  kept:Room_policy.member list ->
  (Room_policy.member list, Pokemon_engine.Failure.cause) result
(** As {!read}, taking slots 1 to N from [kept] (the party at the checkpoint's
    start): only the menu's count and the members after them are read. Every
    member is read when [kept] is empty or the menu shows fewer. *)

val plan :
  Room_policy.member list ->
  (Frlg_battle.Attack_choice.plan, Pokemon_engine.Failure.cause) result
(** {!choose} on the move data loaded from {!move_powers_file}; fails as
    [no_move_data] (it repeats) when the file is missing or malformed. *)

val plan_for_foes :
  ?spa_stage:int ->
  ?acc_stage:int ->
  foes:string list ->
  Room_policy.member list ->
  (Frlg_battle.Attack_choice.plan, Pokemon_engine.Failure.cause) result
(** As {!plan}, ranking the lead's moves by STAB, Gen 3 type effectiveness, and
    optional Sp. Atk / Accuracy stage boosts against [foes]
    ({!Frlg_battle.Move_matchup.rank_moves}). *)

val battler_option : string
(** ["battler"]: the run option (a species slug) naming the member that fights
    trainer battles on walks, while the lead stays in front for wild encounters.
    Unset, the lead fights ({!plan}). *)

val plan_led_by :
  battler:string ->
  Room_policy.member list ->
  (Frlg_battle.Attack_choice.plan, Pokemon_engine.Failure.cause) result
(** {!plan}, led by the first member of species [battler]
    ({!Frlg_battle.Attack_choice.led_by}); played by
    {!Trainer_battles.battler_script}. Fails as [battler_not_in_party] naming
    the party, or [battler_no_damaging_move] (both repeat). *)
