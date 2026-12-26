(** How far along a route a player is: a list of places on a plane, each with a
    line square to the way there that is crossed near or far. So a place passed
    at some distance, as in a dodge, is behind all the same. Distances are
    seconds of running. From [dev/sv/lay_while_walking.py]. *)

type t
(** A route, and how many of its places are behind the player. *)

val start : Sv_rules.Goal_route.point list -> t
(** No place is behind yet. *)

val moved : t -> Goal_walk.pose -> t
(** The player is here now. A place once behind stays so. The last one never is.
*)

val set_back : t -> Goal_walk.pose -> t
(** Something put the player here, as a flee does: the last place behind may be
    ahead again. *)

val left : t -> Sv_rules.Goal_route.point list
(** The places still ahead, the next first; empty only for an empty route. *)

val at_end : t -> Goal_walk.pose -> bool
(** Whether the way to the last place is run: it is near, and little of it is
    left along the way there. *)

val end_heading : t -> float option
(** Of the way to the last place; [None] for a route of fewer than two. *)

val direction : t -> Goal_walk.pose -> float option
(** The heading of the walk from here: to the first place left that is not at
    the player's feet, or to the last. [None] for an empty route. *)
