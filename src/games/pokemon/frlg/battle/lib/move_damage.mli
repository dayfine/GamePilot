(** Gen 3 damage, as pret pokefirered works it out for a move with no weather,
    held item, ability, screen or stat stage in play: [CalculateBaseDamage]
    (src/pokemon.c), then the critical hit ([Cmd_damagecalc]), STAB and the type
    chart ({!Type_chart}, [Cmd_typecalc]) and the 85-100% roll
    ([ApplyRandomDmgMultiplier], src/battle_script_commands.c), integer at each
    step. GamePilot's own: the fork has no damage formula. Pure. *)

type hit = {
  level : int;  (** The attacker's level. *)
  attack : int;
      (** The attacker's Attack for a physical move, Sp. Atk for a special one
          ({!Type_chart.is_physical}), badge boost included ({!badge_boost}). *)
  defense : int;  (** The defender's Defense or Sp. Def, as [attack]. *)
  power : int;  (** The move's base power. *)
  physical : bool;  (** Physical moves do at least 1 before the +2. *)
  stab : bool;  (** The move's type is one of the attacker's: ×15/10. *)
  matchups : Type_chart.matchup list;  (** The chart's entries, in order. *)
}
(** One move on one defender. *)

val badge_boost : int -> int
(** [110 * stat / 100]: a player's stat with its Kanto badge (Boulder: Attack,
    Volcano: Sp. Atk); a wild foe's stats get none. *)

val lowest_roll : int
(** 85: the lowest random percent. *)

val highest_roll : int
(** 100: the highest random percent. *)

val crit_chance : high_critical:bool -> float
(** A critical hit's chance: 1/16, or 1/8 for a high-critical move (one stage up
    in [sCriticalHitChance], [Cmd_critcalc]), with no item or Focus Energy. *)

val damage : hit -> crit:bool -> roll:int -> int
(** The HP the move takes, a critical hit doubling it, for a [roll] of
    {!lowest_roll} to {!highest_roll}; [0] only for a type the defender is
    immune to. *)

val range : hit -> int * int
(** [(least, most)]: the lowest roll without a critical hit, and the highest
    with one. *)
