(** A plan's [legs] event planned on any grid game: legs the plan gives by hand
    ("north 3, east 4") pressed tile by tile with the game's step model. Each
    game's own module names the C++ it ports. Pure. *)

open Grid_maps

val plan :
  Connected_maps.place Grid_planning.Step_model.t ->
  from:Connected_maps.place ->
  Pokemon_engine.Pokemon_action.leg list ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** Each plan leg pressed tile by tile from [from], its steps joined into walk
    legs ({!Grid_planning.Leg.join}) on their own, so two plan legs the same way
    stay two. An error names the first press that goes nowhere, or a leg of
    fewer than one tile. *)
