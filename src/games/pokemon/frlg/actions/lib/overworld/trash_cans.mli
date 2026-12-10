(** Vermilion Gym's two-switch trash-can lock puzzle. Ported from the fork's
    [PokemonFRLG_AutoStoryTrashCans.h]/[.cpp] and [open_gym_door] in
    [PokemonFRLG_AutoStoryEvents.cpp]. *)

val run :
  Checkpoint_state.t ->
  Pokemon_engine.Plan.event ->
  Json_field.obj ->
  (unit, Pokemon_engine.Failure.cause) result
(** Walks between the 15 trash cans in snake order, finds the first switch
    (2-page message) and checks adjacent cans until the second switch (1-page
    message) opens the electric barrier. *)
