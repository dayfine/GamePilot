(** Walks and steps from the reckoned pose, moved unchanged out of
    {!Checkpoint_game}: a route planned and walked ({!Frlg_overworld}), a
    trainer who sees the player fought ({!Trainer_battles}), the player reckoned
    on the walk's last tile; and a plan's [step] onto a scene's tile
    ({!Frlg_overworld.Route_walk.step}). *)

val walk_to :
  ?watch_trainers:bool ->
  Checkpoint_state.t ->
  Pokemon_engine.Pose.grid ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks from the reckoned pose to the target; fails as [position_unknown] with
    none, [no_route] (repeats) when none is planned. *)

val step :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Grid_geometry.Direction.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** One step in the direction, then the event's declared pose. *)
