(** Reader: the menu of a box Pokémon under MOVE POKéMON, from one frame: MOVE,
    SUMMARY, WITHDRAW, MARK, RELEASE, CANCEL. The game anchors a Pokémon's menu
    at its bottom (pokefirered [AddMenu]), so this one, a row longer than
    WITHDRAW's, starts a row higher, and {!Pc_screen.read} does not see its
    cursor on MOVE. Not in the fork. *)

val rows : int
(** 6. *)

val probes : Wire.probe_spec list
(** What {!cursor} reads: the menu's white and each row's arrow. *)

val cursor : Effects.measurements -> int option
(** The row the arrow is on (0 MOVE .. 5 CANCEL), when the menu's white shows
    and exactly one row has an arrow. WITHDRAW's shorter menu, in the same
    place, reads a row too far down: the caller knows which box screen it
    opened. *)
