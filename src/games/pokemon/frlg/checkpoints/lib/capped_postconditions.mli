(** A plan's postconditions under a run's grind cap. *)

val checked :
  grind_cap:int option ->
  Pokemon_engine.Plan.t ->
  Pokemon_engine.Postconditions.t * string list
(** The postconditions a run checks, and the ones it skips, one line each
    (["level mr-mime at least 33 (grind capped at 8)"]): with a grind cap, the
    [knows] and [levels] ones a capped grind does not reach; none without. *)
