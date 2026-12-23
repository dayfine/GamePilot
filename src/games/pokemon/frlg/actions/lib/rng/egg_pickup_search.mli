(** The pickup's search of a hatched egg's (held, pickup) pairs:
    [get_egg_search_results] as [EggRng::pickup_frame_check] calls it
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]). Differs:
    the held advances near the save's are searched too when none on it fits, and
    the pickup window stays wide. *)

module H := Frlg_rng.Rng_calibration_history
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

type t = {
  held : H.state;  (** The held frame the save is taken to hold. *)
  pickup : H.state;  (** The target pickup. *)
  radius : int;
      (** The pickup advances searched each side, at least {!min_pickup_radius}.
      *)
  egg_search :
    held:EM.window -> pickup:EM.window -> MS.observation -> EM.hit list;
  indistinguishable : EM.hit list -> bool;
  log : string -> unit;
}
(** Where an egg is searched for, and with what. *)

val held_search_radius : int
(** 8: the held advances searched each side of the save's. *)

val min_pickup_radius : int
(** 64: the fewest pickup advances searched each side. *)

val near_held : t -> Egg_calibration_refine.search
(** Every held advance within {!held_search_radius}, the save's among them. *)

val recorded :
  t ->
  Egg_calibration_refine.search
  * (unit -> Frlg_rng.Rng_miss_search.observation list)
(** The save's held frame exactly, then {!held_search_radius} round it when
    nothing on it fits, each search logged; and the readings searched so far,
    oldest first. *)
