(** How many more moves each of our members can make before the foe knocks it
    out, from the HP it was last seen with and the most it lost in one turn
    ([hp_seen], [largest_hit]). Each turn brings that hit again; a member off
    the field takes one switching in, with no move. No hit seen: [None]. *)

val few_moves : int
(** At this many moves left or fewer (2) a status user is nearly out: a lasting
    status move is preferred. *)

val moves_left : Catch_state.t -> int -> int option
(** Moves the party slot can still make, from its HP now (on the field) or last
    seen; [None] when its HP or the foe's hit is unknown (assume it is fine). *)

val moves_left_at : Catch_state.t -> slot:int -> hp:float -> int option
(** As {!moves_left} for the slot off the field with the given HP ratio, as a
    revive would leave it; [Some 0]: it would faint on the switch-in. *)

type seen = {
  hp_seen : (int * float) list;  (** As {!Catch_state.t.hp_seen}. *)
  largest_hit : (int * float) list;  (** As {!Catch_state.t.largest_hit}. *)
}
(** What {!Pokemon_catch.Catch_runner} keeps over a battle. *)

val nothing_seen : seen
(** No HP seen, no hit taken. *)

val on_field : seen -> slot:int -> hp:float -> seen
(** The slot is on the field at an action menu with this HP: the drop from the
    HP last seen is a hit. *)

val fainted : seen -> slot:int -> seen
(** The slot fainted: the hit was at least the HP last seen. *)

val healed : seen -> slot:int -> seen
(** The slot was healed: its next HP seen measures no hit. *)

val revived : seen -> slot:int -> hp:float -> seen
(** The slot was revived to this HP ratio. *)
