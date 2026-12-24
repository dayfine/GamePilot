(** One-tile tap legs with Rocket Hideout / Viridian Gym spin-tile slide
    tracking. *)

val walk_legs :
  Checkpoint_state.t ->
  Pokemon_engine.Pokemon_action.leg list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Steps each leg one tile per tap, waiting out any spin-tile slide it lands on
    and updating the reckoned pose. After each leg it waits until a bump into a
    wall is over, so that the next press can turn the player: during the bump it
    would step a tile. *)
