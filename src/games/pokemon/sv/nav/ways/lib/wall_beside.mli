(** Keeps a player beside the wall a leg runs along, by the ground close ahead
    ({!Way_shown.near}). GamePilot's own. *)

type t
(** What the last pictures say. *)

val start : t
(** Before the first. *)

val look : t -> Way_shown.t -> t
(** After this picture, the next in time. *)

val heading : t -> Sv_rules.Route_legs.beside -> lead:float -> float
(** At most 35 degrees off a near wall; with none near, turns toward a far wall
    (capped at 15 degrees past a wall ahead, and off one across the bow). [lead]
    with walls on both sides or none, a close drop, or little seen. *)
