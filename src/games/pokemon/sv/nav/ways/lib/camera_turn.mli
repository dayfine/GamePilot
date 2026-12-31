(** The turn of the camera a leg begins with. Until it is over the camera does
    not show what the leg leads by. *)

type t
(** A turn, and what ends it. *)

val round_to : Sv_rules.Route_legs.side -> came:float -> t
(** To a side, from the heading the player came with. *)

val toward : float -> came:float -> t
(** To the heading of what was seen before the leg began. *)

val is_under_way : Way_shown.t -> t -> bool
(** Whether the picture's camera is still short of it. *)
