(** The audit after a move pass: which targets are still not filled, from a
    reading of the destination boxes alone, in National Dex order. Every target
    slot must have been read, so an unread slot is never taken for a gap. *)

type missing = {
  target : Dex_layout.target;
  occupant : Home_box.observation;
      (** [Empty], or the Pokémon there that does not fit. *)
}
(** A target not filled, and what its slot holds instead. *)

val find :
  Home_box.observed -> Dex_layout.selection -> (missing list, string) result
(** The targets of [selection] the reading does not show filled, in National Dex
    order; an error naming the first target slot (in that order) that was not
    read. *)
