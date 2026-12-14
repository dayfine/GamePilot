(** A hatched egg's reading turned into one decided hit of a calibration
    history, levelled with Rare Candies while its pairs differ. Port of
    [refine_egg_calibration]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngLoopRoutines.cpp]):
    the egg search's (held, pickup) pairs, one side kept, and
    {!Frlg_rng.Rng_calibration_history.update} after each search. Differs: each
    candied reading narrows the pairs found so far (the fork searches again with
    its filters' IV ranges, kept across levels: the same pairs); a candy that
    fails, or a reading that fails after it, keeps the pairs, as the fork's
    search on unchanged filters does; the egg's slot is the steps' (the fork's
    [from_last]). *)

module H := Frlg_rng.Rng_calibration_history
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

type options = {
  take_first : bool;  (** Keep the held side of each pair, else the pickup. *)
  advance_radius : int;  (** [update_history]'s [advance_radius]. *)
}
(** [EggRefineOptions], less [from_last]. *)

val held_options : options
(** The held check's: the held side, radius 1. *)

val pickup_options : options
(** The pickup check's: the pickup side, radius 2. *)

type game_steps = {
  use_rare_candy : unit -> bool;
      (** One Rare Candy on the hatched egg, back to the overworld; [false] when
          it failed. *)
  read_again : unit -> MS.observation option;
      (** Its Summary read again, back to the overworld. *)
  log : string -> unit;
}
(** What {!refine} does in the game. *)

type search = {
  pairs : MS.observation -> EM.hit list;
      (** The fork's [get_egg_search_results] for a reading. *)
  indistinguishable : EM.hit list -> bool;
      (** No reading can tell the pairs' eggs apart. *)
}
(** The egg search, apart from the game. *)

type result = { hits : H.state list; uncertain : H.uncertain; history : H.t }
(** The kept side of the last search, and the updated histories. *)

val indistinguishable :
  gender_threshold:int ->
  ?parents:Frlg_rng.Egg_search.parents ->
  EM.hit list ->
  bool
(** The fork's [all_indistinguishable] for pairs: every egg the same nature,
    gender and IVs (with the parents' IVs inherited when given; without them,
    the same own IVs and inheritance). *)

val refine :
  game_steps ->
  search ->
  options ->
  H.uncertain ->
  H.t ->
  max_length:int ->
  H.calibrations ->
  candies:int ->
  MS.observation ->
  result
(** Searches the reading; until {!Frlg_rng.Rng_calibration_history.update}
    finishes, a Rare Candy and a narrowing by the new reading, at most [candies]
    times, the last search forced to finish. [calibrations]: what the attempt
    was timed with. *)
