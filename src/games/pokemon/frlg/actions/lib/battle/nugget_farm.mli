(** AutoStory's ["nugget_farm"] action: repeatedly walks to Nugget Bridge's
    Rocket, receives a Nugget, loses the battle intentionally so the player
    blacks out back to Cerulean's Pokemon Center, and repeats [count] times.
    Ported from the fork's [nugget_farm] in
    Programs/AutoStory/PokemonFRLG_AutoStoryEvents.cpp. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Runs [count] Nugget Bridge blackout rounds back to [nurse]. *)
