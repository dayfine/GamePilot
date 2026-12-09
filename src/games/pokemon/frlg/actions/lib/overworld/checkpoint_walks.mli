(** Walks and steps from the reckoned pose: a route planned and walked
    ({!Frlg_overworld}), a trainer who sees the player fought
    ({!Trainer_battles}), the player reckoned on the walk's last tile; and a
    plan's [step] onto a scene's tile ({!Frlg_overworld.Route_step.step}). *)

val walk_to :
  ?watch_trainers:bool ->
  ?avoid_holes:bool ->
  ?count_tiles:bool ->
  Checkpoint_state.t ->
  Pokemon_engine.Pose.grid ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks to the target: fails as [position_unknown], [no_route] (repeats), or
    [no_damaging_move] when no member can damage a trainer fought by
    {!Trainer_battles.damage_script} ([watch_trainers]). Keeps off holes
    ([avoid_holes], default); counts wild legs on screen ([count_tiles]). *)

val walk_outdoors :
  Checkpoint_state.t -> (unit, Pokemon_engine.Failure.cause) result
(** Walks from the reckoned indoor pose to the nearest outdoor tile where Fly
    works; fails as [position_unknown] with none, [no_route] (repeats) when no
    walk reaches outdoors. *)

val step :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Grid_geometry.Direction.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** One step in the direction, then the event's declared pose. *)
