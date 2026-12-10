(** A catch's chip plan: damaging moves whose damage the game's steps worked out
    before the battle, and how much knock-out risk chipping may take on
    ({!Chip_choice}). GamePilot's own: the fork has no catch policy. Pure. *)

type hit_share = {
  share : float;  (** The HP it takes, as a fraction of the foe's max HP. *)
  chance : float;  (** How likely this damage is, 0 to 1. *)
}
(** One damage a move can do (a roll, with or without a critical hit). *)

type move = {
  slot : int;  (** 1-based party slot of the member that knows the move. *)
  move_slot : int;  (** 1-based move slot of the damaging move. *)
  least : float;
      (** The least HP it takes, as a fraction of the foe's max HP: no critical
          hit, the lowest roll, the member's weakest possible stats. *)
  most : float;
      (** The most: a critical hit, the highest roll, the strongest stats. *)
  hits : hit_share list;
      (** Every damage it can do at the strongest stats, with its chance. *)
}
(** A damaging move a catch may chip with. *)

type t = {
  moves : move list;
  hp_error : float;
      (** How far the foe's true HP ratio may be from the one read (the HP bar's
          segment), on either side. *)
  ko_risk : float;
      (** The highest knock-out chance (0 to 1) a risky chip may have. *)
  ko_budget : float;
      (** Risky chips stop once the battle's knock-out chances add up to this.
      *)
  require_status : bool;
      (** When [true], the foe is statused first while a status user is left. *)
}
(** Chipping by damage worked out: a move whose [most] cannot knock the foe out
    while one is left, else a risky one within [ko_risk] and [ko_budget]. *)

val ko_chance : move -> float -> float
(** [ko_chance move hp]: the chance the move takes at least [hp] (a fraction of
    the foe's max HP), from its [hits]; [1.0] for [hp] at or below 0. *)
