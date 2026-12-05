(** Which spares to move into which empty target slots, from one reading of the
    source and destination boxes. Each target is checked in layout order: filled
    when a fitting copy is there, blocked when another Pokémon is, skipped when
    unread; an empty one gets the first fitting spare in the source boxes' order
    (by box, then slot), when there is one. *)

type move = {
  target : Dex_layout.target;
  source : Home_box.place;  (** Where the spare is. *)
  pokemon : Home_box.pokemon;  (** The spare. *)
}
(** One spare to carry into one empty target slot. *)

type blocked = { target : Dex_layout.target; occupant : Home_box.pokemon }
(** A target slot holding a Pokémon that does not fit it. *)

type t = {
  moves : move list;  (** In layout order, at most the limit. *)
  available : int;  (** Moves found before the limit. *)
  blocked : blocked list;  (** In layout order. *)
  placed : int;  (** Targets already filled. *)
  unread : int;  (** Target slots the reading did not cover. *)
  padding : (Home_box.place * Home_box.pokemon) list;
      (** Pokémon in the milestone's boxes on slots no target uses. *)
}
(** What one reading allows: the moves, and how the other targets stand. *)

val find :
  source_boxes:int list ->
  Home_box.observed ->
  Dex_layout.selection ->
  limit:int option ->
  t
(** The moves for [selection]'s targets, the first [limit] of them (all when
    [None]). *)
