(** A plan's single [step], beside the walk ({!Route_walk}): moved out of
    Route_walk unchanged, to keep that file within the lint's length. *)

val step :
  Route_walk.t ->
  Route_walk.at ->
  Grid_geometry.Direction.t ->
  (Route_walk.at, Pokemon_engine.Failure.cause) result
(** One step toward the direction from [at]: a turn tap if the player faces
    another way, then the D-pad held one tile at a walk, with no interrupt
    watched. For the step onto a tile that sets off a scene (a coord event, as
    the Three Island Bikers' rows): its text shows at once, which a walk's
    message interrupt would press B through, and B answers a scene's question
    NO; the plan's next event plays it. Not in the fork. Fails as
    [step_unsupported] where the press goes nowhere, takes a warp or may meet a
    wild battle. *)
