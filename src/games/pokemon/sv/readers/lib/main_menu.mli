(** Reader: SV's main menu (X) as the tutorial shows it, two rows, Options and
    Save, in a slate panel at the right (console A, English, 2026-11-30, 1080p).
    The highlighted row is a yellow bar, the other slate; a row is told by a
    strip near the bar's right end (x 1700 to 1780, y 265 to 295 for Options, 80
    lower for Save). The full menu after the tutorial has more rows and is not
    read here. *)

val rows : int
(** How many rows the tutorial's menu has, and so how many strips are read: 2.
*)

val options_row : int
(** The row {!cursor} returns with Options highlighted: 0. *)

val save_row : int
(** The row {!cursor} returns with Save highlighted: 1. *)

val strip_box : int -> Switch.Native_box.t
(** Row [i]'s strip, counted from the top: x 1700 to 1780, y 265 to 295 moved 80
    down per row. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The rows' strips. *)

val cursor : Effects.measurements -> int option
(** The highlighted row, one strip yellow and the other slate
    ({!Menu_colors.slate}); [None] on any other screen. *)
