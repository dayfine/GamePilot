(** Keeps a player beside the wall a leg runs along, by the ground close ahead
    ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the last pictures say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. *)

val heading : t -> Sv_rules.Route_legs.beside -> lead:float -> float
(** At most 35 degrees to the open side of the leg's near wall. With none near,
    30 degrees more to its side unless [lead] turns there, and no less than to
    the wall as seen far ahead. [lead] itself with walls on both sides or none,
    a drop close by before the wall, or no wall and little seen. *)
