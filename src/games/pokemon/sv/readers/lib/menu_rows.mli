(** Reader: where the main menu's cursor is once the story has opened all of it
    (console A, 2026-12-05, 1080p, Scarlet in Traditional Chinese and Violet in
    English): on the lead party card at the left, or on one of the six rows at
    the right, Bag first (Bag, Boxes, Picnic, Poké Portal, Options, Save). The
    menu keeps the row it was left on, so a run reads the cursor before it
    presses.

    The highlighted place is a yellow bar, read on a strip near its end as
    {!Menu_highlight} reads it: the party card's (x 250 to 330, y 175 to 200;
    (244, 204, 0), stddevs summing to 2) and each row's (x 1700 to 1780, y 265
    to 295, then 80 lower each). A strip is lit when {!Menu_colors.yellow} with
    stddevs summing to 30 at most. The other rows are not read for their colour,
    which takes the background's over a bright sky (up to (95, 124, 154)); the
    Bag's highlighted item row runs under the party strip, yellow but with text
    over it (stddevs summing to 178), and does not light it. *)

(** The menu's cursor. *)
type t =
  | Party  (** on the lead party card *)
  | Row of int  (** on a row, 0 (Bag) to 5 (Save) *)

val bag_row : int
(** The Bag's row: 0. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The seven strips' colours. *)

val read : Effects.measurements -> t option
(** The one lit strip's place; [None] when none or more than one is lit: the
    menu is closed. *)
