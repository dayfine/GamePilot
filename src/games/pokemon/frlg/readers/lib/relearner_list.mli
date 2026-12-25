(** Reader: the arrow of the Move Maniac's list of moves on Two Island
    (pokefirered learn_move.c, [sMoveRelearnerListMenuTemplate]). The list stays
    up, with its arrow, behind the screen's questions and pages. GamePilot's
    own: the fork has no reader for it. Placed from pret's window, not yet
    checked against a capture. *)

val rows : int
(** Rows the list shows at once: 7. *)

val row_top : int -> int
(** The top of row [i]'s font cell, in game pixels. *)

val probes : Wire.probe_spec list
(** One per shown row. *)

val row : Effects.measurements -> int option
(** The shown row the arrow is on, from 0; [None] on any other screen. *)
