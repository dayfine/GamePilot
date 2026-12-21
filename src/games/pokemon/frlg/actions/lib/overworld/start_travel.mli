(** A checkpoint's start reached from wherever the save stands: the moves
    {!Start_connection} plans, made one by one with the walks, {!Fly} and the
    {!Seagallop} the plans' own events use. A run's move to its start
    (Checkpoint_game) goes through it, so a plan may follow any other, passed or
    reloaded. Not in the fork (see {!Start_connection}). *)

val connect :
  Checkpoint_state.t ->
  Pokemon_engine.Pose.grid ->
  (unit, Pokemon_engine.Failure.cause) result
(** Moves the player to the start. Fails as [position_unknown] with no reckoned
    pose, [no_connection] (repeats) when no move is planned or
    {!Start_connection.max_moves} are not enough, or a move's own cause (a Fly
    with no [--options fly_slot=N] fails as [fly_slot_unset]). *)
