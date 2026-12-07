(** Reader: the black of a game loading after its launch, and the black of the
    game entering the overworld from its title. Ported from the fork's game
    loading check (NintendoSwitch_GameEntry.cpp) and the black screen watch of
    PLZA's entry from the title (PokemonLZA_GameEntry.cpp), black as the fork's
    black test has it (CommonTools/Images/SolidColorTest.cpp). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes both reads need, for a game picture at [picture] in the frame. *)

val loading : Effects.measurements -> bool
(** Both loading boxes are black. [false] when a probe is missing. *)

val entering : Effects.measurements -> bool
(** The entering box is black. [false] when its probe is missing. *)
