(** The floors every standard Pokemon Center shares, one map file each
    ([pokemon_center_1f.json], [pokemon_center_2f.json]) in PokemonSimulation's
    runtime format: what is the same in all of them. {!Standard_center} gives a
    floor its name, warps and people. They live here, not in PokemonSimulation:
    its maps are one per Center, and these are shared by all. *)

val first_floor : string
(** [pokemon_center_1f.json]: LAYOUT_POKEMON_CENTER_1F, the nurse and the PC's
    stand. *)

val second_floor : string
(** [pokemon_center_2f.json]: LAYOUT_POKEMON_CENTER_2F and the people behind the
    counter, without the doors there (the attendants lead the player through).
    Column 14 of rows 4 to 8 is blocked, unlike pret's map: on the consoles,
    east taps stop at column 13. *)
