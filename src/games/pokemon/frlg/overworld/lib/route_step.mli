(** A plan's single [step], beside the walk ({!Route_walk}): moved out of
    Route_walk unchanged, to keep that file within the lint's length. *)

val step :
  Route_walk.t ->
  Route_walk.at ->
  Grid_geometry.Direction.t ->
  (Route_walk.at, Pokemon_engine.Failure.cause) result
(** One step toward the direction from [at], with no interrupt watched, for the
    step onto a tile that sets off a scene: a walk would press B through its
    text, answering NO. Not in the fork. Fails as [step_unsupported] where the
    press goes nowhere, takes a warp or may meet a wild battle. *)
