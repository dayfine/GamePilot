(** Reader: the BDSP battle move list (the Fight sub-menu's four move rows), its
    rows' PP cells and the moves with no PP left.

    GamePilot's own reader (not in the fork, whose BDSP catcher counts presses
    and never reads the move list). Each row ends in a light PP cell holding
    "left/max"; BDSP draws that number yellow at half its PP or less, orange at
    a quarter or less and red at none, so a row whose number is red is a move
    the game will not use (pressing A on it does nothing). Colour only, so it
    does not depend on the game's language. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The four rows' PP cell and PP number probes, relative to [picture]. *)

val shown : Effects.measurements -> bool
(** The move list is up: the PP cells of its first two rows read light and flat.
    A Pokémon with one move shows one row and does not read as shown. *)

val out_of_pp : Effects.measurements -> int -> bool option
(** [out_of_pp m move_slot]: [Some true] when the 1-based [move_slot]'s PP
    number is red (no PP left), [Some false] when it is not, [None] when the
    list is not {!shown} or the slot is not 1 to 4. *)
