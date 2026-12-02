(** Reader: SV Bag screen and its third item row (index 2), used in 01.08 to
    select Mom's Sandwich in the Key Items pocket. Language-agnostic: uses two
    [Box_color] probes over the top orange Bag header and row 2's solid yellow
    highlight.

    Measured on console A (Scarlet, 2026-12-01):
    - Bag header (x=600..900, y=15..50): RGB (226, 107, 13).
    - Row 2 selected (x=650..1000, y=355..400): RGB (250, 200, 0).
    - Row 2 unselected: RGB (211, 216, 223). *)

(** What the Bag screen shows. *)
type t =
  | Closed  (** Bag orange header not shown. *)
  | Open  (** Bag is open, row 2 is not highlighted. *)
  | Row2_selected  (** Bag is open and row 2 is highlighted yellow. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Two [Box_color] probes for the Bag orange header and row 2 highlight. *)

val read : Effects.measurements -> t
(** Classify the current frame's Bag state. *)
