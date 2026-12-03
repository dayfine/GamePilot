(** Reader: SV battle party / forced switch-in list (slots 0..5). Uses the
    left-side party card background strip so it works across all game languages
    with six [Box_color] probes.

    Measured on console A (Violet, 2026-12-02, forced switch-in after faint):
    - Selected row (x=260..340): RGB (248, 195, 0), stddev sum <= 10.
    - Unselected rows (x=260..340): RGB (34, 56, 79), stddev sum <= 15. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Six [Box_color] probes over the solid card strip of party slots 0 to 5. *)

val read : Effects.measurements -> int option
(** [Some slot] ([0..5]) when exactly one party row is bright yellow and at
    least one other row is solid dark navy; [None] otherwise. *)
