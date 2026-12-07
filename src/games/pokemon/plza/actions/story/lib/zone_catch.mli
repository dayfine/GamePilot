(** Wild Zone 1's catches for the fourth and fifth species, the plan's
    [catch_in_zone]: ported from PokemonLZA_AutoStoryCatches.cpp, 12 throws as
    the fork's (PokemonLZA_AutoStoryConsoleActions.cpp). The party bar's count
    decides which species is due; its route is walked by the map and
    {!Zone_throws.catch_at_stop} throws at its end; [short_of_species] when the
    party misses its target.

    Where it differs: the fork keeps both routes in code
    (PokemonLZA_AutoStoryZone1.h); here each plan holds its own catch's route.
*)

type routes = {
  fourth_species : Plza_walk.Map_leg.waypoint list option;
      (** From off Taunie's rocks to the fourth species' spot. *)
  fifth_species : Plza_walk.Map_leg.waypoint list option;
      (** From where the fourth was caught to the fifth species' spot. *)
}
(** The plan's routes to each catch's spot, [None] where it gives none. *)

val max_throws : int
(** 12. *)

val run : Steps.game_steps -> max_throws:int -> routes -> Steps.outcome
(** The catch, up to [max_throws] throws, as above. *)
