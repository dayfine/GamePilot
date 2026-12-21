(** A pass's withdrawals and Day Care moves followed in the living dex file and
    the borrowed file ({!Living_dex_borrowed}) when no kept census stands for
    the boxes ({!Living_dex_deposits}): a shiny taken from its own filled slot
    is borrowed in the party, one left at the Day Care is borrowed there, and
    one taken back is in the party again. GamePilot's own. *)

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
(** The withdrawals, then the moves; every borrowed row shown borrowed where it
    is. A withdrawal not from its species' filled slot, or a Day Care move of a
    species neither borrowed nor in its filled slot, is not known. Pure: a
    deposit back in the slot gives the shiny back ({!Living_dex_deposits}). *)
