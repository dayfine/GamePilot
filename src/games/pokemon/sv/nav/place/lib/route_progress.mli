(** How far along a route a player is: a list of places on a plane, each with a
    line that is crossed near or far, so a place passed at some distance, as in
    a dodge, is behind all the same. The line is square to the direction midway
    between the way there and the way on; at a corner over 120 degrees, to the
    way there, and at the first place to the way on. Distances are seconds of
    running. GamePilot's own. *)

type t
(** A route, and how many of its places are behind the player. *)

val start :
  from:Sv_rules.Goal_route.point -> Sv_rules.Goal_route.point list -> t
(** Of a walk that begins at [from]. No place is behind yet. *)

val moved : t -> Sv_motion.Goal_walk.pose -> t
(** The player is here now. Places get behind in their order: the next one from
    0.5 before its line, then maybe the one after it too. One behind stays so,
    and the last one never is. *)

val set_back : t -> Sv_motion.Goal_walk.pose -> t
(** Something put the player here, as a flee does: the last place behind may be
    ahead again. *)

val left : t -> Sv_rules.Goal_route.point list
(** The places still ahead, the next first; empty only for an empty route. *)

val behind : t -> int
(** How many of its places are behind. *)

val at_end : t -> Sv_motion.Goal_walk.pose -> bool
(** Whether the way to the last place is run: every other place is behind, it is
    near, little is left along the way there, and the player is in line with it
    or well past it. That way is from the place before it or, on a route of one
    place, from where the walk began. *)

val to_go : t -> Sv_motion.Goal_walk.pose -> bool
(** Whether there is still way to go to the last place: another one is left, or
    more than a little is left along the way there, or the player is not in line
    with it; well past it, only when far to its side. This and {!at_end} may
    both be false, never both true. *)

val end_heading : t -> float option
(** Of the way to the last place; [None] for an empty route. *)

val direction : t -> Sv_motion.Goal_walk.pose -> float option
(** The heading of the walk from here: to the first place left that is not at
    the player's feet, or to the last. [None] for an empty route. *)
