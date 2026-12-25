(** Where the moves of the Move Maniac's list sit on the screen
    ({!Frlg_readers.Relearner_list}), for {!Line_reading}. Placed from
    pokefirered's window (learn_move.c), not yet checked against a capture. *)

val row : int -> Text_lines.t
(** Shown row [i] (0..6): a move's name, or CANCEL on the last line. *)
