(** Walks and steps from the reckoned pose: a route planned and walked
    ({!Frlg_overworld}), a trainer who sees the player fought
    ({!Trainer_battles}), the player reckoned on the walk's last tile; and a
    plan's [step] onto a scene's tile ({!Frlg_overworld.Route_step.step}). *)

val walk_to :
  ?watch_trainers:bool ->
  ?avoid_holes:bool ->
  Checkpoint_state.t ->
  Pokemon_engine.Pose.grid ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks from the reckoned pose to the target; fails as [position_unknown] with
    none, [no_route] (repeats) when none is planned. With [watch_trainers] the
    party's moves are read first ({!Trainer_attackers.read}; the last read kept
    in {!Checkpoint_state.t}'s [party_moves] until forgotten) and a trainer
    battle is fought with {!Trainer_battles.damage_script}; it fails as
    [no_damaging_move] when no member can deal damage. With [avoid_holes]
    ([true] by default) the walk never steps onto a hole
    ({!Frlg_overworld.Frlg_steps.with_holes_avoided}). *)

val step :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Grid_geometry.Direction.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** One step in the direction, then the event's declared pose. *)
