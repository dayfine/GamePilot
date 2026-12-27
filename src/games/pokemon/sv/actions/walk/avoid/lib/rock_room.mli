(** How much room a way leaves to ground not to run on: points of it (a rock, a
    wall), seen from the walk, on the walk's plane. Ground does not move or see,
    so it needs less than a Pokémon and is judged over less of the way; but a
    way that ends in it is worse than a battle. Distances are seconds of
    running. GamePilot's own. *)

type points = Sv_motion.Recorded_path.point list
(** Near enough together that no way passes between two. *)

val at : points -> float * float -> float
(** The room of a place: the distance to the nearest point, less what it needs;
    far below any Pokémon's where the player's body would touch one. Infinity
    without points. *)

val along : ?horizon:float -> points -> (float -> float * float) -> float
(** The least room of a way, where it is this many seconds from now, looked
    along for [horizon] seconds of running (1.5 when left out). Infinity when it
    only leads away from all, as when the walk stands near one. *)
