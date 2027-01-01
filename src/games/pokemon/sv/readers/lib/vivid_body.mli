(** Bodies of a colour so strong that nothing plain has it, whatever stands
    behind, for {!Standout_lawn}: yellow (Raichu, Girafarig), orange
    (Volcarona), light blue (Golduck), and on grass hot pink (Flamigo, darker in
    the shade). Rock, gravel, water and companions are told apart by shape and
    by what is round them; some crystals, a painting on a station's wall and a
    little of a river are not. *)

val seen : Wire.Blob_find.blob list -> Standout_shapes.box list
(** Every such body in the probe's pieces, where a wild Pokémon may be. *)
