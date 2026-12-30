(** Linear equations, as many as unknowns. GamePilot's own. *)

val solve : float array array -> float array -> float array option
(** [solve rows right]: the [x] with [rows * x = right]; [None] when no single
    one is. *)
