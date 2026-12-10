(** How a FireRed list menu scrolls (pokefirered src/list_menu.c): going down,
    the cursor walks the window's rows until it reaches the window's
    [scroll_row], then stays there while the list moves up under it, so each tap
    past the first [shown_rows] list rows shows one more on the window's bottom
    row. The list does not wrap, so after [n] taps from the top the cursor is on
    list row [n] wherever it is drawn. The bag (6 rows shown, the cursor
    stopping on the fourth) and the TM Case (5 shown, also the fourth) scroll
    this way. *)

type window = {
  shown_rows : int;  (** rows the window shows *)
  scroll_row : int;  (** the window row (from 0) the cursor stops on *)
}
(** A list menu's window and where its cursor stops. *)

val taps_to_reveal : window -> int -> int
(** Taps DOWN from the list's top before list row [k] (from 0) shows: 0 while
    [k] is one of the first [shown_rows], else the taps that bring it onto the
    window's bottom row, [k - (shown_rows - 1) + scroll_row]. *)

val revealed_row : window -> int -> int
(** The window row list row [k] shows on after {!taps_to_reveal}: [k] itself
    among the first [shown_rows], else the bottom row. *)

val taps_onto : window -> int -> int
(** Taps DOWN, after {!taps_to_reveal}, that put the cursor on list row [k]: [k]
    minus the taps already made. *)
