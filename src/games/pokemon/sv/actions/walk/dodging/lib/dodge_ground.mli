(** The turn a walk's look at the ground beside it asks for
    ({!Sv_avoid.Ground_centering}): towards the side the looks lean to where
    only a side is clear and the walk is well off its line, and none towards a
    wall or a drop, so none at all between two. It asks for neither while the
    walk dodges a Pokémon or runs from one: the dodge has weighed the ground
    already. GamePilot's own. *)

type t
(** The ground seen so far. The last look counts however old it is: {!start}
    anew when the view has changed since, as after a battle. *)

val start : t
(** None yet. *)

val seen : t -> Sv_avoid.Ground_centering.reading -> t
(** With a look at the ground added. *)

val turn :
  t -> Known_on_plane.t -> began_ms:float -> t_ms:float -> want:float -> float
(** The turn to ask for at [t_ms] in the place of [want], by the last look: the
    one that centres the walk, if that look gave one, only a side was clear in
    it, {!centres} holds and the sticks sent last have started, at [began_ms].
    Otherwise [want], or none when that leads towards a wall or a drop. *)

val dodges : Known_on_plane.t -> t_ms:float -> bool
(** Whether the walk dodges a Pokémon or runs from a "!" then. *)

val centres : t -> Known_on_plane.t -> bool
(** Whether the ground seen so far leans to one side, or has a wall or a drop on
    one side only, and the walk is well off its line. Near the line it is never
    centred: a recording has run there. *)
