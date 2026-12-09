(** A plan's [legs] event planned: legs the plan gives by hand ("north 3, east
    4"), turned into the walk's legs over FireRed's step rules, as the fork's
    [fixed_route] does for its walk (AutoStory/PokemonFRLG_AutoStoryLegs.cpp,
    walked by [walk_legs] in PokemonFRLG_AutoStoryEvents.cpp). The fork's [taps]
    variant is not ported. Pure. *)

open Grid_maps

val plan :
  Frlg_steps.world ->
  from:Connected_maps.place ->
  Pokemon_engine.Pokemon_action.leg list ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** Each plan leg pressed tile by tile from [from], its steps joined into walk
    legs ({!Grid_planning.Leg.join}) on their own, so two plan legs the same way
    stay two. An error names the first press that goes nowhere, or a leg of
    fewer than one tile. *)
