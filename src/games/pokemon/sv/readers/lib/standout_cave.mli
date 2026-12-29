(** The wild Pokémon that stand on the blue stone of Area Zero's cave, for
    {!Standout_pokemon}, by what is warm, pink or pale over it. It holds in the
    cave alone: over grass, water or shaded rock it reads people and stones as
    Pokémon.

    A shape with some skin, red hair or orange cloth in it is a person.

    Not read: a blue, violet, grey or dark Pokémon, most small far ones, one
    that touches a person, a narrow one right beside the player, and a Garganacl
    cut off there. A bag, glove or shoe can still be read as a Pokémon. *)

val stone : Wire.Blob_find.filter
(** The colour of the cave's floor, lit or shaded. *)

val area : Standout_pokemon.area
(** The cave. A sighting's [grass] is the share of its feet with stone right
    under them or cut off by the picture's edge. Nothing is doubtful. *)
