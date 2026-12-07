(** Reader: the new game's "Confirm Choices" screen, and which of its three rows
    is highlighted (0 "Change hair color", 1 "Change look", 2 "Ready!"). Ported
    from the cursor read in PokemonLZA_IntroScreens.cpp: the dotted background
    dark and blue, and of the three row strips exactly one white and the others
    slate.

    Where it differs: a plain row's slate is wider, for frames a tenth dimmer.
    Not ported: the name and language OCR the fork checks before it confirms. *)

val ready_row : int
(** 2: "Ready!". *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!read} needs, for a game picture at [picture] in the frame. *)

val read : Effects.measurements -> int option
(** The highlighted row, or [None] on any other screen (or a missing probe). *)
