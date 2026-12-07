(** Reader: SV battle move selection menu (slots 0..3). Uses the four stacked
    right-side move card backgrounds so it works across all game languages with
    four [Box_color] probes. The selected row reads about (252, 201, 0), the
    others about (52, 66, 84). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Four [Box_color] probes over the right-hand solid background of move slots 0
    to 3. *)

val read : Effects.measurements -> int option
(** [Some slot] ([0..3]) when slot 0 is a valid move row (yellow or navy),
    exactly one move row is bright yellow, and at least one other row is solid
    dark navy, or dark and even as the rows over orange sand read; [None]
    otherwise. *)
