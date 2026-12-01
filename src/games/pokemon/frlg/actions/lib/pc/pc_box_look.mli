(** A look at the PC's screen for the box walk ({!Pc_box_walk.look}): the frame
    read by {!Frlg_readers.Pc_screen}, the cursor row's label as
    {!Pc_deposit.label} reads it, and on a box screen PKMN DATA's species
    ({!Pc_deposit.species_shown}), whether it is blank and whether it names an
    item ({!Frlg_readers.Pc_box_screen}). Moved out of {!Pc_withdraw} unchanged.
*)

val look : unit -> Pc_box_walk.look
(** The screen now. *)

val describe : Pc_box_walk.look -> string
(** The look as the log prints it: the screen, the cursor, the label, the
    species and the item line. *)
