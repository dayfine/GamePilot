(** Out of a building whose exit mat is below the player (a Pokémon Center, the
    Day Care house): Down held until the door's fade, up to 10 s; on a miss B
    for 1 s and again, six tries in all; after the fade 2.5 s for the fade-in.
    Ported from the Pokémon Center exit of [PokemonFRLG_Navigation.cpp], on the
    D-pad. *)

val leave : log:(string -> unit) -> place:string -> unit -> bool
(** Out of [place] (named in the log lines); [false] when the fade never came.
    The caller's probes must include {!Frlg_readers.Screen_facts}'s. *)
