(** A Switch miss's search: the seeds and advances near the attempt's target
    whose Pokémon shows the Summary's reading ({!Frlg_rng.Rng_miss_search}),
    narrowed by later readings after Rare Candies ({!Frlg_rng.Rng_miss_refine}).
    The fork's [get_search_results] and [all_indistinguishable]
    (Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp). *)

type target = {
  seeds : string;
  seed_shift : int;
  seed : int;
  delay_ms : int;
  advance : int;
}
(** The seed table and encounter timing the attempt targeted. *)

(** How the game generates the encounter. *)
type encounter =
  | Method1  (** A stationary Method 1 gift. *)
  | Roamer
      (** A roaming legendary: Method 1 with the roamer's IVs, at level 50. *)
  | Wild of { slots : Frlg_rng.Wild_encounter.slot array; super_rod : bool }
      (** An encounter from the active slot table. *)

type t
(** One miss's search inputs: its species' base stats and the seed table. *)

val load : species:string -> encounter:encounter -> target -> (t, string) result
(** The inputs, or why they could not be found. *)

val observed :
  t ->
  levels_gained:int ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.observation
(** The reading as searched: a roamer's level is 50 plus the Rare Candies'
    [levels_gained], as the fork reads it; others' as read. *)

val search :
  ?seed_radius:int ->
  ?max_advances_radius:int ->
  t ->
  advances_radius:int ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list
(** The matching states within [advances_radius] (widened while none match),
    nearest first. [seed_radius] and [max_advances_radius] (defaults
    {!Frlg_rng.Rng_miss_search}'s) apply to a [Wild] encounter only. *)

val refine :
  t ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list ->
  Frlg_rng.Rng_miss_search.hit list
(** The hits that also show a later reading. *)

val origins :
  t ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list ->
  Frlg_rng.Rng_miss_refine.origin list
(** Every seed, advance and method the hits give for the reading
    ({!Frlg_rng.Rng_miss_refine.origins}). *)

val determined :
  t ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list ->
  bool
(** The fork's [result_determined]: the hits all one state, or all the same
    Pokémon, so no Rare Candy can tell them apart. *)

val separating_level :
  t ->
  candies:int ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rng_miss_search.hit list ->
  int option
(** The first level [candies] more Rare Candies can reach (at most 100) at which
    the hits show different stats
    ({!Frlg_rng.Rng_miss_refine.first_separating_level}); [None]: no candy in
    reach tells them apart. *)

val report : t -> Frlg_rng.Rng_miss_search.hit list -> string
(** {!Frlg_rng.Rng_miss_search.format_miss_report} for the target. *)

val describe_observation :
  species:string -> encounter -> Frlg_rng.Rng_miss_search.observation -> string
(** The reading for the log; a wild one names its species. *)
