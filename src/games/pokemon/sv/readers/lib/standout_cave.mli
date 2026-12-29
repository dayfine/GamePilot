(** The wild Pokémon that stand on the blue stone of Area Zero's cave, for
    {!Standout_pokemon}, by what is warm, pink or pale over it. It holds in the
    cave alone: over grass, water or shaded rock it reads people and stones as
    Pokémon.

    Not read: a blue, violet, grey or dark Pokémon, most small far ones, and one
    narrower than the player right beside them. Part of a person can be read as
    a Pokémon. *)

val stone : Wire.Blob_find.filter
(** The colour of the cave's floor, lit or shaded. *)

val area : Standout_pokemon.area
(** The cave. A sighting's [grass] is the share of its feet with stone right
    under them or cut off by the picture's edge. Nothing is doubtful. *)
