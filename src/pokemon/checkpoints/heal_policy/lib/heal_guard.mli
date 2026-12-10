(** Whether a battle's HP heal should go ahead this turn, or the lead should
    attack instead: the heal-loop guards asked before an HP rule ({!Heal_rule})
    heals. Pure and game-agnostic; HP in any one unit, turns from
    {!Hit_history}. Ported from the fork's FRLG League policy
    ([PokemonFRLG_AutoStoryBattlePolicy.h]/[.cpp], rows 3 and 7) and policy B of
    PokemonSimulation's [docs/battles/pokeguy-conditions.md]; the differences
    are listed in heal_guard.ml. An unknown hit or heal (a heal of 0 or less is
    no measurement) lets the heal go ahead. *)

(** What the lead did on a turn. *)
type turn =
  | Healed  (** a medicine (any item on the lead) *)
  | Attacked  (** anything else: a move *)

type view = {
  hp : float;  (** the lead's HP now *)
  max_hp : float;  (** its full HP, in the same unit *)
  last_hit : float option;
      (** the HP it lost on the foe's last turn; [None] before any *)
  recent : turn list;  (** its turns so far, the latest first *)
  heal : float option;
      (** the HP the medicine heals, before capping at [max_hp]; [None] (or 0 or
          less) unknown *)
}
(** What the guards read of the battle. *)

(** The guards' call, with a reason for the log. *)
type decision =
  | Heal of string  (** the rule may heal *)
  | Attack of string  (** the lead attacks instead *)

val most_heals_in_a_row : int
(** 2: after this many medicine turns in a row, the lead attacks. *)

val decide : view -> decision
(** [Attack] after {!most_heals_in_a_row} medicine turns in a row; [Attack] when
    both the hit and the heal are known and the heal's actual gain (capped at
    the HP missing) is not more than the hit (so it would not lift HP above the
    hit either); else [Heal]. *)

val applies_to : Heal_rule.t -> bool
(** The guards gate a rule that heals on HP ([Hp_yellow], [Hp_below]); a status
    cure heals regardless (it still counts as a medicine turn). *)
