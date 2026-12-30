(** Keeps a player beside the wall a leg runs along, by the ground close ahead
    ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the last pictures say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. *)

val heading : t -> Sv_rules.Route_legs.beside -> lead:float -> float
(** Where to run on a leg that leads to [lead], while the leg's wall is read: at
    most 35 degrees off its near end, or 30 degrees more to its side than [lead]
    if it stands more than three seconds of running away. [lead] itself with a
    wall on both sides or none. *)
