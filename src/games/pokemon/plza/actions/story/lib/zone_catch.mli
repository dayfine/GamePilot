(** Wild Zone 1's catches for the fourth and fifth species (03.10, 03.11), the
    plan's [catch_in_zone]: ported from PokemonLZA_AutoStoryCatches.cpp (with
    its party slot count and its way to a zone spot), 12 throws as the fork's
    (PokemonLZA_AutoStoryConsoleActions.cpp).

    The party bar's count (settled, {!Catch_plan.settled_party_slots}, looks 250
    ms apart) decides the catch: 5 or more, nothing to catch; 4, the fifth at
    the end of the plan's [fifth_species] route (the 80 spot), walked by the map
    ({!Plza_walk.Map_walk.walk_legs}); else the fourth at the end of its
    [fourth_species] route (by the road entry to the 100 spot), from Taunie's
    rocks: the map's pin must be within 8 of the rocks, else [chain_off_start]
    ("rocks not left", off its start as a start check is, so the run reloads),
    then L (100 ms, released 150), the left stick left 900 ms (released 300) off
    the rocks, and the route by the map. At the spot (named by the route's last
    waypoint) {!Zone_throws.catch_at_stop}. Done when the party reaches its
    target (read again after throws); else [short_of_species].

    Where it differs: the fork keeps both routes in code
    (PokemonLZA_AutoStoryCatches.cpp, PokemonLZA_AutoStoryZone1.h); here each
    plan holds the route of its own catch, and a catch the party calls for with
    no route in the plan fails [chain_off_start], so a reload tries again (03.10
    holds only [fourth_species], 03.11 only [fifth_species]). *)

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
