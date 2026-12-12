(** AutoStory's solo-lead ["grind"] action: paces in a grass patch and fights
    wild battles with the lead until its level reaches the plan's target,
    healing at a nurse every [heal_every] battles if needed. Ported from the
    fork's Programs/AutoStory/PokemonFRLG_AutoStoryGrind*. *)

val handles : Json_field.obj -> bool
(** True when [args] uses AutoStory's solo-lead schema (has ["slot"]). *)

val decode_grid_pose :
  where:string -> Json_field.obj -> (Pokemon_engine.Pose.grid, string) result
(** Decodes a [{"map", "tiles": [[x, y], ...], "facing"?}] grid pose object. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Paces and fights wild battles until the target slot reaches [level], or for
    one round of [encounters] battles when ["round": true] is set (for repeating
    checkpoints that save at a nurse between rounds). *)

val check :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Reads and logs the target slot's current level without pacing for battles
    (the fork's [grind_check]). *)

val level :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Checks that [slot]'s level is at least [min] (within 2 levels tolerance, as
    the fork's [level] action in PokemonFRLG_AutoStoryMember.cpp). *)
