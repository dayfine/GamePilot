(** The turn of the camera a leg begins with. Until it is over the camera does
    not show what the leg leads by. *)

type t
(** A turn, and what ends it. *)

val to_the : Sv_rules.Route_legs.side -> float -> float
(** So many degrees to a side, as a heading: to the left below 0. Of a heading:
    how far to that side it lies. *)

val round_to : Sv_rules.Route_legs.side -> came:float -> t
(** To a side, from the heading the player came with: over once the camera is
    half round, 45 degrees from there. *)

val toward : float -> came:float -> t
(** To what was seen at this heading before the leg began. It is over once the
    camera is within 10 degrees of where that leads now, or, when it lay over 55
    degrees from the heading the player came with, 45 degrees less than that. *)

val is_under_way : t -> leads_at:float -> Way_shown.t -> bool
(** Whether the picture's camera is still short of its end. [leads_at]: where
    the leg leads now. *)
