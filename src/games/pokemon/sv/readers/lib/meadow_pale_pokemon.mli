(** Reader: wild Pokémon of the colours the herd reader cannot see, on Area
    Zero's grass: violet-white (Venomoth, flying low), pink (Chansey) and
    red-pink (Medicham, and the "!" over any Pokémon). GamePilot's own; the fork
    uses a trained object detector there.

    Not found: pale ones on the ground (Meditite) and dark flyers. A flyer's box
    hangs above the ground, so it reads as standing farther off than it is. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The violet, pink and red-pink probe over the whole frame. *)

val sightings : Effects.measurements -> Overworld_pokemon.sighting list
(** The Pokémon in view, nearest (lowest on screen) first: blobs of a size and
    grass ring their colour asks for, outside {!Overworld_pokemon.on_ground}'s
    excluded places, the player's own box (a red pack and gloves) and a crystal
    tree's glitter, boxes that touch joined. None when the probe is missing. *)
