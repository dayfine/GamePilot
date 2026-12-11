(** What a level-up is answered with, per member: which offered moves it learns
    and over what, and whether it may evolve. A battle levels several members at
    once ({!Level_up}), so the plan gives a policy per party slot or species,
    and a default. Pure. *)

(** Which known move a rule replaces on the list to forget from. *)
type replacing =
  | Named of string  (** a known move, by its slug *)
  | Slot of int  (** a row on the list (0-3), whatever move sits there *)

type move_rule = {
  learn : string;  (** the move offered, a slug *)
  replacing : replacing;  (** the known move or row it is learned over *)
}
(** One move-learning rule: when [learn] is offered, forget [replacing]. *)

type policy = {
  rules : move_rule list;
      (** in the plan's order; of the rules that learn the move offered, the
          first whose move to forget is known and not kept is taken (several
          name fallbacks for a member whose moves are not known ahead), any move
          no rule names is declined *)
  evolve : bool;  (** let an evolution run; else cancel it with B *)
  keep : string list;
      (** moves never forgotten, slugs: a rule that would forget one is declined
          instead (the catcher's Spore and Stun Spore) *)
}
(** One member's level-up policy. *)

type t = {
  by_slot : (int * policy) list;  (** party slots from 1 *)
  by_species : (string * policy) list;  (** slugs *)
  default : policy;
}
(** Policies for every member in a level-up run. *)

val for_everyone : policy -> t
(** One policy for every member: no per-slot or per-species entries, only the
    default. What a Rare Candy uses, since it levels one member. *)

val decline_all : policy
(** No rules, no evolution, nothing kept. *)

val kept : policy -> string option -> bool
(** Whether the known move (as read; [None] when it did not read) may not be
    forgotten: a kept one, or an unread one while any move is kept. *)

val for_member : t -> slot:int -> species:string -> policy
(** The slot's policy, else the species', else the default. *)

val rule_for : move_rule list -> offered:string -> move_rule option
(** The first rule in the list whose [learn] matches [offered]. *)

val describe_rule : move_rule -> string
(** ["mean-look over lick"] or ["recycle over move 0"]. *)
