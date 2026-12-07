(** One move a [remember_moves] event has a party member remember, from the
    summary's remember list (the moves it has known, or could have learned by
    its level, and does not know now). *)

type t = {
  row : int option;
      (** The move's row in the remember list as it stands when this move is
          picked (from 0; a move remembered earlier in the event has left the
          list). The list opens on row 0 and wraps. [None]: the first row whose
          icon shows [move_type]. *)
  move_type : Move_type.t;
      (** The type the row's icon must show before the move is picked, and the
          learned move's slot after. *)
  forget_slot : int option;
      (** The move slot (1 to 4) the move replaces when the member knows four
          moves. With a free slot the move goes last, named or not; [None] fails
          on four moves. *)
}
(** A move to remember. *)

val to_string : t -> string
(** ["row 3 fire"] (["first row fire"] with no row), with [" over slot 1"] when
    a slot is named. *)
