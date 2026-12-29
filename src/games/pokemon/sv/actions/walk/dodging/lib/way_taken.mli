(** A stretch of the way as the walker takes it ({!Way_source.run}): the sticks
    that go out, their line, and the wait after them, which is among the moves
    only when nothing runs ({!Walk_stands.then_waits}). A path is laid without
    the points already behind, from where the estimate has the player at the
    start; one that ends after a time runs all of it from there. Where no sticks
    run it so, or they would turn the camera over 90 degrees more than planned,
    it is laid whole from its own start: one already run may be run again.
    GamePilot's own. *)

val on_the_run :
  Sv_place.Walk_estimate.t ->
  at_ms:float ->
  starts_ms:float ->
  turned:float ->
  camera:Sv_ways.Path_sticks.camera_wish ->
  Way_source.run ->
  Walk_stands.t * Sv_ways.Path_sticks.laid
(** Taken at [at_ms]'s picture, the old sticks running on until [starts_ms]. A
    path's line begins as if those had not been [turned] so far right: the new
    ones get their turn on top. Moves given as they are keep the line from where
    they were worked out to begin, corrected by the estimate since. *)

val from_a_stand :
  Sv_place.Walk_estimate.t ->
  now:float ->
  camera:Sv_ways.Path_sticks.camera_wish ->
  Way_source.stretch ->
  Walk_stands.t * Sv_ways.Path_sticks.laid
(** For a player who stands now. Moves given as they are run from here. *)

val from_here :
  Sv_place.Walk_estimate.t ->
  now:float ->
  camera:Sv_ways.Path_sticks.camera_wish ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_ways.Path_sticks.laid
(** These moves, with the camera's tilt if one is wished, for a player who
    stands now. *)
