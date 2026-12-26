(** Where on the screen a thing that stands out may be a wild Pokémon. *)

val possible : Standout_shapes.box -> bool
(** Not the player, not a companion's shoe, leg or pack (too short for what
    stands that low), not cut off by the picture's top or left edge. *)

val beside_player : Standout_shapes.box -> bool
(** Partly behind the player or the player's arms. *)

val part_of_a_person : Standout_shapes.box -> bool
(** Whether it is so short for its place on the screen that a companion's shoe,
    leg or pack would be. *)

val possible_but_low : Standout_shapes.box -> bool
(** {!possible}, or a {!part_of_a_person}. *)

val beside_players_middle : Standout_shapes.box -> bool
(** {!possible_but_low} for a colour the player has none of: only the player's
    own middle hides it. *)

val possible_beside_player : Standout_shapes.box -> bool
(** The same for a colour the player has none of: a Pokémon half behind the
    player counts. *)

val behind_players_body : pack_top:float -> Standout_shapes.box -> bool
(** Hidden in part by the player's middle, below the top row of the pack: no
    hair, for a colour the player has nowhere else. *)

val feet_shown : Standout_shapes.box -> bool
(** Not cut off by the picture's lower edge. *)
