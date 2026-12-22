(** A pass's withdrawals and Day Care moves followed in the living dex file and
    the borrowed file ({!Living_dex_borrowed}) when no kept census stands for
    the boxes ({!Living_dex_deposits}): a shiny taken from its own filled slot
    is borrowed in the party, one left at the Day Care is borrowed there, and
    one taken back is in the party again. A deposit back in the slot gives the
    shiny back ({!Living_dex_deposits}). GamePilot's own. *)

type t = {
  file : Living_dex_file.t;  (** Each borrowed shiny's row shown borrowed. *)
  borrowed : Living_dex_borrowed.t;
  unknown : string list;
      (** Why some change is not known: the file goes stale. *)
}
(** The two files after the changes, and what they cannot tell. *)

val apply :
  Frlg_checkpoints.Box_deposits.withdrawal list ->
  Frlg_checkpoints.Box_deposits.party_move list ->
  Living_dex_file.t ->
  Living_dex_borrowed.t ->
  t
(** Pure. Not known: a withdrawal not from its species' filled slot, unless it
    names a slot outside the living dex (that changes nothing), and a Day Care
    move of a species not borrowed whose own slot is neither filled nor empty.
    Every borrowed row is shown borrowed. *)
