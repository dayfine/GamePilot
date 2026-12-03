(** Reader: SV battle move selection menu (slots 0..3). Uses the four stacked
    right-side move card backgrounds so it works across all game languages with
    four [Box_color] probes.

    Measured on console A (Violet, 2026-12-02, Venonat battle):
    - Selected row (x=1760..1840): RGB (252, 201, 0), stddev sum <= 10.
    - Unselected rows (x=1760..1840): RGB (52, 66, 84), stddev sum <= 15. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of move slots 0
    to 3. *)

val read : Effects.measurements -> int option
(** [Some slot] ([0..3]) when slot 0 is a valid move row (yellow or navy),
    exactly one move row is bright yellow, and at least one other row is solid
    dark navy; [None] otherwise. *)
