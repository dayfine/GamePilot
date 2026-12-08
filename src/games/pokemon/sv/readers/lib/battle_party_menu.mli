(** Reader: SV battle party / forced switch-in list (slots 0..5). Uses the
    left-side party card background strip so it works across all game languages
    with six [Box_color] probes. The selected row reads about (248, 195, 0), the
    others about (34, 56, 79). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Six [Box_color] probes over the solid card strip of party slots 0 to 5. *)

val row_id : int -> string
(** The probe id of row [slot]'s box, for a reader of the same boxes
    ({!Evolution_scene}). *)

val read : Effects.measurements -> int option
(** [Some slot] ([0..5]) when exactly one party row is bright yellow with blue
    at most 35 (a yellow battle court reads blue about 57) and at least one
    other row is solid dark navy; [None] otherwise. *)
