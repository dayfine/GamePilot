(** Keeps a player beside the wall a leg runs along, by the ground close ahead
    ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the last pictures say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. *)

val heading : t -> Sv_rules.Route_legs.beside -> lead:float -> float
(** Where to run on a leg that leads to [lead]: at most 35 degrees to the open
    side of the leg's wall or, with none in three seconds of running and [lead]
    not turning to it, 30 degrees more to its side. [lead] itself with walls on
    both sides or none, a drop before the wall, or no wall and little seen. *)
