(** Bodies of a colour so strong that nothing plain has it, whatever stands
    behind, for {!Standout_pokemon}: yellow (Raichu, Girafarig), orange
    (Volcarona), and on grass light blue (Golduck) and hot pink (Flamigo, darker
    in the shade). Rock, gravel, water and companions are told apart by shape
    and by what is round them. *)

val seen : Wire.Blob_find.blob list -> Standout_shapes.box list
(** Every such body in the probe's pieces, where a wild Pokémon may be. *)
