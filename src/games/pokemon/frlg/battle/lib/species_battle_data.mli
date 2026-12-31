(** FireRed's species catch rates and types ([species_battle.txt]), compiled in
    so {!Species_battle} and {!Kanto_types} need no filesystem lookup. *)

val text : string
(** The raw text of [src/games/pokemon/frlg/assets/species_battle.txt]. *)
