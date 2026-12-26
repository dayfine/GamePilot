(** Light violet to pink bodies (Venomoth, Espeon, Chansey) by their colour
    alone, for {!Standout_pokemon}: no grass, rock, path or water is that colour
    in light or shade, so it does not matter what stands behind. *)

val seen : Wire.Blob_find.blob list -> Standout_shapes.box list
(** Every such body in the probe's pieces that is large, wide and solid enough,
    where a wild Pokémon may be. *)

val sighting : Standout_shapes.box -> Overworld_pokemon.sighting
(** As the other readers report one. *)

val box_at : Overworld_pokemon.sighting -> Standout_shapes.box
(** Its box. *)
