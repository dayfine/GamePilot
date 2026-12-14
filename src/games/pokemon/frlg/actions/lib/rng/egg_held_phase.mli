(** The egg RNG's held phase: [EggRng::reset_and_check_seed] (held branch) and
    [EggRng::held_frame_check]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) with the
    fork's calibration histories ({!Frlg_rng.Egg_calibration_histories}): each
    reset timed from them, the seed found at the pond, a commit on the fork's
    rule, then the egg taken, hatched and searched to learn whether the held
    frame was hit. Differs: no Rock Smash, the hatch on {!Egg_hatch_ride}'s lap,
    no parents' IVs, and {!Log_only} (details in the .ml). *)

module H := Frlg_rng.Rng_calibration_history
module EH := Frlg_rng.Egg_calibration_histories
module EM := Frlg_rng.Egg_miss_search
module MS := Frlg_rng.Rng_miss_search

include module type of struct
  include Egg_held_phase_types
end

val reset_and_check_seed :
  game_steps -> target -> state -> (seed_check * state, string) result
(** One reset on calibrations chosen from the histories; a seed found feeds the
    wild history (2 long, advance radius 2). An error when Down never went black
    or the seed ID failed. *)

val commits : state -> target_seed:int -> seed:int -> bool
(** The fork's rule: save only after a held hit, on the target seed. *)

val held_frame_check :
  game_steps -> target -> state -> seed:int -> (check * state, string) result
(** Back to the man, the commit rule, the egg taken, hatched, read and searched
    on [seed], the held history refined, and whether the held frame was hit. An
    error when the egg did not hatch or read, or the frame was missed after a
    save (the fork: redo the prep). *)

val run :
  ?hist:EH.t ->
  ?save:(EH.t -> unit) ->
  game_steps ->
  target ->
  H.calibrations ->
  max_resets:int ->
  (end_ * state, string) result
(** Resets from {!start} ([hist] when given; each reset's histories to [save])
    until a lock-in or [max_resets], then back to the last save. An error when a
    reset, check or the return fails, or {!max_failed_searches} searches in a
    row match nothing. *)
