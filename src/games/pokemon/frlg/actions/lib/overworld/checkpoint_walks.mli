(** Walks and steps from the reckoned pose: a route planned and walked
    ({!Frlg_overworld}), a trainer who sees the player fought
    ({!Trainer_battles}), the player reckoned on the walk's last tile; and a
    plan's [step] onto a scene's tile ({!Frlg_overworld.Route_step.step}). *)

val walk_to :
  ?gait:Frlg_overworld.Route_legs.gait ->
  ?watch_trainers:bool ->
  ?fight_wild:bool ->
  ?avoid_holes:bool ->
  Checkpoint_state.t ->
  Pokemon_engine.Pose.grid ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks from the reckoned pose to the target, at [gait] (default the run's);
    fails as [position_unknown] with none, [no_route] (repeats) when none is
    planned. [watch_trainers]: fights with {!Trainer_battles.damage_script}
    ([no_damaging_move] when no member can); [avoid_holes] (default): no hole.
*)

val walk_outdoors :
  Checkpoint_state.t -> (unit, Pokemon_engine.Failure.cause) result
(** Walks from the reckoned indoor pose to the nearest outdoor tile where Fly
    works; fails as [position_unknown] with none, [no_route] (repeats) when no
    walk reaches outdoors. *)

val checkpoint_fly_game_steps : Checkpoint_state.t -> Fly_args.game_steps
(** A Fly's party read when no slot is given: the party's moves, read once and
    kept as a trainer walk keeps them. *)

val ensure_party_moves : Checkpoint_state.t -> unit
(** Reads and caches the party's moves if not yet read (skipped on early Pallet
    Town maps where the party may be empty). *)

val ensure_party_moves_if_overworld : Checkpoint_state.t -> unit
(** Calls {!ensure_party_moves} when [party_moves] is empty and the screen shows
    a quiet overworld (no fade, battle or dialog). *)

val step :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Grid_geometry.Direction.t ->
  (unit, Pokemon_engine.Failure.cause) result
(** One step in the direction, then the event's declared pose; with
    [way = Some "trainer_wait"], waits for trainer dialog and fails as
    [trainer_wait_timeout] if none shows. *)

val walk_fixed_legs :
  ?gait:Frlg_overworld.Route_legs.gait ->
  ?watch_trainers:bool ->
  ?fight_wild:bool ->
  Checkpoint_state.t ->
  Pokemon_engine.Pokemon_action.leg list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks the plan's legs from the reckoned pose
    ({!Frlg_overworld.Fixed_legs.plan}); fails as [position_unknown] with none,
    [bad_legs] (repeats) when a leg's press goes nowhere. [gait] as
    {!walk_to}'s. *)

val walk_tap_legs :
  Checkpoint_state.t ->
  Pokemon_engine.Pokemon_action.leg list ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks the plan's legs one walking tap per tile (the fork's [legs:taps]). *)

val cure_statuses :
  Checkpoint_state.t -> (unit, Pokemon_engine.Failure.cause) result
(** Cures any statused party member using the first held status cure item. *)
