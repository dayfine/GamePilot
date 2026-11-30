(** Who attacks in a battle that must be won by damage (a trainer battle), and
    with which moves: never a move that does no damage, so a battle cannot loop
    on a status move the foe already has, or on False Swipe, which leaves the
    foe 1 HP. Pure: the party's moves come from the game's readers, each move's
    power and effect from {!Move_powers}.

    GamePilot's own: the fork's FireRed farmers
    (Programs/Farming/PokemonFRLG_EliteFourFarmer.cpp) name a move per opposing
    species in the program, and its other trainer battles use the lead's first
    move. Game-agnostic but kept with FireRed, its one user: it moves to
    [src/pokemon] once a second game uses it. *)

val damaging : Move_powers.move -> bool
(** A move that takes the foe's HP down whatever the foe does: power above 0,
    and not one of {!never_chosen}. *)

val never_chosen : string list
(** The effects of moves with power that are never chosen: False Swipe
    (["false-swipe"], leaves the foe 1 HP), Self-Destruct and Explosion
    (["explosion"]: the user faints, which fails a battle with no one to send
    in), Dream Eater (only a sleeping foe), Snore (only a sleeping user), Spit
    Up (only after Stockpile), Fake Out (only on the first turn), and Counter,
    Mirror Coat and Bide (only the damage the user took, nothing against a foe
    that uses status moves). *)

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
