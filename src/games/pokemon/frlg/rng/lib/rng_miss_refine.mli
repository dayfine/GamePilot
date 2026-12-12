(** A miss's hits narrowed by a later reading of the same Pokémon (after a Rare
    Candy), and whether they all generate the same Pokémon.

    Port of [all_equal], [all_indistinguishable] and [are_indistinguishable]
    from [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp],
    and of the narrowing the fork gets from [update_filters] (IV ranges kept
    across levels): here the earlier hits are kept that also show the new
    reading. *)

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
