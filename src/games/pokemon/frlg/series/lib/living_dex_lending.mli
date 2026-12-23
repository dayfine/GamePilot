(** A pass's withdrawals and Day Care moves followed in the living dex file and
    the borrowed file ({!Living_dex_borrowed}) when no kept census stands for
    the boxes ({!Living_dex_deposits}): a shiny taken from its own filled slot
    is borrowed in the party, one left at the Day Care is borrowed there, and
    one taken back is in the party again. A deposit back in the slot gives the
    shiny back ({!give_back}). GamePilot's own. *)

type t = {
  file : Living_dex_file.t;  (** A borrowed shiny's row shown borrowed. *)
  borrowed : Living_dex_borrowed.t;
  unknown : string list;
      (** Why some change is not known: the file goes stale. *)
}
(** The two files after the changes so far, and what they cannot tell. *)

val start : Living_dex_file.t -> Living_dex_borrowed.t -> t
(** The files before the pass, every borrowed row shown borrowed. *)

val withdraw : t -> Frlg_checkpoints.Box_deposits.withdrawal -> t
(** After the withdrawal. Not known: one not from its species' filled slot,
    unless it names a slot outside the living dex (that changes nothing). *)

val move : t -> Frlg_checkpoints.Party_moves.t -> t
(** After the party move. Not known: a Day Care move of a species not borrowed
    whose own slot is neither filled nor empty. *)

val give_back : t -> t
(** After a deposit filled a row of [file]: a borrowed shiny whose slot is
    filled again is borrowed no more. *)
