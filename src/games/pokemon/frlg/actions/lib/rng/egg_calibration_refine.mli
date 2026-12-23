(** A hatched egg's reading turned into one decided hit of a calibration
    history, levelled with Rare Candies while its pairs differ. Port of the egg
    calibration's refine (PokemonFRLG_RngLoopRoutines.cpp): the egg search's
    (held, pickup) pairs, one side kept, and
    {!Frlg_rng.Rng_calibration_history.update} after each search; the candy and
    the reading again are {!Rng_candy_refinement}'s steps, the pair loop its
    own. Differs: a candied reading narrows the pairs found so far, and a failed
    candy keeps them (details in the .ml). *)

module H := Frlg_rng.Rng_calibration_history
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

type options = {
  take_first : bool;  (** Keep the held side of each pair, else the pickup. *)
  advance_radius : int;
      (** The history update's advance radius: how far a kept state may lie from
          the history's to count as the same. *)
  history_settles_ties : bool;
      (** Differs: the resolved hits choose between tied advances. On for the
          held side: near the target only a few frames give an egg, so eggs of
          the target seed keep showing the same tied ones. *)
  attempts_settle_ties : bool;
      (** Differs: after that, an advance near a hit of 3 or more attempts, the
          newest among them, settles the tie. On for the held side. *)
  confirm_lone : bool;
      (** Differs: a match nothing else ties with is recorded only once a
          candied reading shows it too (with candies to use). On for the pickup
          side, whose wide search finds a chance match in many eggs. *)
}
(** How one side of the egg is refined. *)

val held_options : options
(** The held check's: the held side, radius 1. *)

val pickup_options : options
(** The pickup check's: the pickup side, radius 2. *)

type search = {
  pairs : MS.observation -> EM.hit list;
      (** The egg search's (held, pickup) pairs for a reading. *)
  indistinguishable : EM.hit list -> bool;
      (** No reading can tell the pairs' eggs apart. *)
}
(** The egg search, apart from the game. *)

val narrow : search -> MS.observation -> EM.hit list -> EM.hit list
(** The pairs that also show this reading of the same egg. *)

type result = { hits : H.state list; uncertain : H.uncertain; history : H.t }
(** The kept side of the last search, and the updated histories. *)

val indistinguishable :
  gender_threshold:int ->
  ?parents:Frlg_rng.Egg_search.parents ->
  EM.hit list ->
  bool
(** Whether the pairs' eggs all look the same: the same nature, gender and IVs
    (with the parents' IVs inherited when given; without them, the same own IVs
    and inheritance). *)

val refine :
  log:(string -> unit) ->
  Rng_candy_refinement.candies ->
  search ->
  options ->
  H.uncertain ->
  H.t ->
  max_length:int ->
  H.calibrations ->
  MS.observation ->
  result
(** Searches the reading; until {!Frlg_rng.Rng_calibration_history.update}
    finishes, a Rare Candy on the candies' slot and a narrowing by the new
    reading, at most [max_rare_candies] times, the last search forced to finish.
    [calibrations]: what the attempt was timed with. *)
