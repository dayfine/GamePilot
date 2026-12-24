(** A miss's hits narrowed by a later reading of the same Pokémon (after a Rare
    Candy), and whether they all generate the same Pokémon.

    Port of [all_equal], [all_indistinguishable] and [are_indistinguishable]
    from [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp],
    and of the narrowing the fork gets from [update_filters] (IV ranges kept
    across levels): here the earlier hits are kept that also show the new
    reading. {!first_separating_level} is GamePilot's own: the fork levels up to
    its candy limit even when no level can tell the states apart. *)

(** How the Pokémon was generated. *)
type generator =
  | Stationary of { roaming : bool }
      (** Method 1; [roaming]: a roaming legendary's IVs. *)
  | Wild of { slots : Wild_encounter.slot array; super_rod : bool }
      (** The active slot table, Methods 1, 2 and 4. *)

val refine :
  generator ->
  base_stats:Base_stats.entry ->
  Rng_miss_search.observation ->
  Rng_miss_search.hit list ->
  Rng_miss_search.hit list
(** The hits whose Pokémon also shows the new observation, in order. *)

type origin = {
  hit : Rng_miss_search.hit;  (** Its seed and advance. *)
  rng_method : Rng_state.rng_method;  (** Which states hold its IVs. *)
  pokemon : Pokemon_generation.result;  (** What they generate. *)
}
(** One way the Pokémon read may have been generated. *)

val origins :
  generator ->
  base_stats:Base_stats.entry ->
  Rng_miss_search.observation ->
  Rng_miss_search.hit list ->
  origin list
(** Every way a hit generates a Pokémon that shows the observation, in the hits'
    order: a wild hit once per method that does, as the methods share the PID
    and differ in the IVs. GamePilot's own. *)

val indistinguishable :
  generator ->
  base_stats:Base_stats.entry ->
  Rng_miss_search.observation ->
  Rng_miss_search.hit list ->
  bool
(** Every hit generates the same species, level, nature, gender and IVs (fewer
    than two hits: [true]): no reading tells them apart. *)

val all_equal : Rng_miss_search.hit list -> bool
(** Every hit the same seed and advance (fewer than two hits: [true]). *)

val one_pokemon : Rng_miss_search.hit list -> bool
(** Every hit gives one PID from one seed row, whatever its advance (no hits:
    [false]): the miss names the seed, not the advance. *)

val first_separating_level :
  generator ->
  base_stats:Base_stats.entry ->
  max_level:int ->
  Rng_miss_search.observation ->
  Rng_miss_search.hit list ->
  int option
(** The lowest level above the observation's, at most [max_level], at which the
    hits' Pokémon (those showing the observation) have different stats: the
    level a Rare Candy reading must reach to tell them apart. [None] when no
    such level is in reach. *)
