(** Reader: SV's Yes/No choice, a white box right of a prompt with the
    highlighted answer a yellow bar (console A, English, 2026-11-30, 1080p; the
    options' "Would you like to save these settings?" and the save's "Would you
    like to save your adventure so far?" put it in the same place). An answer is
    told by a strip of its bar (x 1600 to 1700, y 622 to 652 for Yes, 80 lower
    for No). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two answers' strips. *)

val yes_highlighted : Effects.measurements -> bool option
(** [Some true] with Yes highlighted, [Some false] with No; [None] when the
    choice is not shown (one strip yellow, the other light grey). *)
