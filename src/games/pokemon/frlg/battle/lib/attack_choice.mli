(** Who attacks in a battle that must be won by damage (a trainer battle), and
    with which moves: never a move that does no damage, so a battle cannot loop
    on a status move the foe already has, or on False Swipe, which leaves the
    foe 1 HP. Pure: the party's moves come from the game's readers, each move's
    power and effect from {!Move_powers}.

    GamePilot's own: the fork's farmers
    (Programs/Farming/PokemonFRLG_EliteFourFarmer.cpp) name a move per foe
    species instead. Game-agnostic, kept with FireRed until a second game. *)

val damaging : Move_powers.move -> bool
(** A move that takes the foe's HP down whatever the foe does: power above 0,
    and not one of {!never_chosen}. *)

val never_chosen : string list
(** The effects of moves with power that are never chosen: those that leave the
    foe 1 HP, faint the user, or work only in some conditions (a sleeping foe or
    user, the first turn, after Stockpile, or the damage the user took). *)

val is_two_turn : string -> bool
(** [true] when the move slug is a two-turn attack (e.g. [dig], [fly],
    [solar-beam]). *)

val is_spread : string -> bool
(** [true] when the move slug hits multiple targets in a double battle (e.g.
    [surf], [razor-leaf], [earthquake]). *)

type member = {
  slot : int;  (** The party slot, from 1. *)
  moves : string list;  (** Its moves as read, by slug, move slot 0 first. *)
}
(** A party member and what it knows. *)

type attacker = {
  slot : int;  (** The party slot, from 1. *)
  move_slots : int list;
      (** Its damaging moves' slots (from 0), the strongest first, then by slot.
      *)
}
(** A member that can deal damage, and how. *)

type plan = {
  lead : int list;
      (** The lead's (slot 1's) damaging moves' slots, strongest first; [[]]
          when it has none. *)
  backups : attacker list;
      (** The other members that can deal damage, the one with the strongest
          move first (ties by slot): who is switched in when the lead has no
          damaging move left with PP, then the next. *)
}
(** The battle's attackers in the order they are used. *)

val choose : Move_powers.t -> member list -> (plan, string) result
(** The plan for this party, slot 1 the lead. A move the table does not list
    counts as not damaging. [Error] says why when no member knows a damaging
    move, naming each member's moves. *)

val led_by : int -> plan -> (plan, string) result
(** The plan with the member in this party slot (from 1) fighting first, the
    lead attacking with nothing so the battle switches it in on turn one; slot 1
    keeps the plan. [Error] when that member knows no damaging move. *)
