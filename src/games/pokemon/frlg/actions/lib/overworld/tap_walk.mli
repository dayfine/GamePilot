(** One-tile tap legs with Rocket Hideout / Viridian Gym spin-tile slide
    tracking. *)

val walk_legs :
  Checkpoint_state.t ->
  Pokemon_engine.Pokemon_action.leg list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Steps each leg one tile per tap, waiting out any spin-tile slide it lands on
    and updating the reckoned pose. After each leg it waits (650 ms from the
    leg's last tap: ours, not the fork's) until a bump into a wall is over, in
    which a press would step a tile instead of turning the player. *)
