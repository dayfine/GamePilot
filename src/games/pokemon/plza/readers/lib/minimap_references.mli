(** The minimaps the fork records at checkpoint starts, named for the place each
    shows: [after-taunie-battle], [station-front], [pokemon-center-door] and
    [wild-zone-1-gate]. Copied from the fork's
    Programs/AutoStory/ReferenceData/plza-minimap-*.json, recorded by
    PokemonLZA_AutoStory.cpp's Record Start Minimaps: each a 16 x 16 grid of
    cell colours over the minimap's box, as 16 ["rrggbb"] strings of 16 cells,
    row by row. Read by {!Minimap}. *)

val all : (string * string list) list
(** Each reference's name and its 16 rows of cells. *)
