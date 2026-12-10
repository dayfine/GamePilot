(** AutoStory's ["setup_battle"] action: fights a trainer battle using the
    fork's [goal-based-setup] policy (status cures, HP recovery with heal-loop
    guard, then X-item setup towards the step's stage goals before attacking).
    Ported from Programs/AutoStory/PokemonFRLG_AutoStoryBattlePolicy*. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs a trainer battle with the setup policy configured in [args]. *)
