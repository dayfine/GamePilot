(** Where on the screen a thing that stands out may be a wild Pokémon. *)

val possible : Standout_shapes.box -> bool
(** Not the player, not a companion's shoe, leg or pack (too short for what
    stands that low), not cut off by the picture's top or left edge. *)

val part_of_a_person : Standout_shapes.box -> bool
(** Whether it is so short for its place on the screen that a companion's shoe,
    leg or pack would be. *)

val possible_but_low : Standout_shapes.box -> bool
(** {!possible}, or a {!part_of_a_person}. *)

val possible_beside_player : Standout_shapes.box -> bool
(** The same for a colour the player has none of: a Pokémon half behind the
    player counts. *)

val possible_beside_hair_and_pack : Standout_shapes.box -> bool
(** {!possible_beside_player} or a {!part_of_a_person}, but not where the
    player's hair or pack may be: a Pokémon half behind the player counts only
    beside the legs. *)
