(** A Switch miss whose reading matches several states, narrowed with Rare
    Candies before it is decided: each candy levels the caught Pokémon, whose
    new stats rule some states out. The soft reset gives the candies back. Port
    of [refine_calibration_with_rare_candy] (PokemonFRLG_RngLoopRoutines.cpp),
    the candy [use_rare_candy] (PokemonFRLG_RngNavigation.cpp) via
    {!Rare_candy}. Differs: stats are read from the Summary; a failed candy
    decides once on the hits so far; no candy is spent when no reachable level
    tells the states apart ({!Rng_miss_searcher.separating_level}). *)

type game_steps = {
  use_rare_candy : slot:int -> bool;
      (** From the overworld: one Rare Candy on [slot] (from 1), declining moves
          and evolution, back to the overworld; [false] when it failed. *)
  read_miss : slot:int -> Rng_miss_calibration.summary_miss option;
      (** From the overworld: [slot]'s Summary read again, back to the
          overworld. *)
}
(** What the refinement does in the game. *)

val live_game_steps : log:(string -> unit) -> species:string -> game_steps
(** {!Rare_candy.run} with {!Pokemon_battle.Level_up_policy.decline_all}, and
    {!Summary_shiny_check.check_summary}. *)

type candies = {
  max_rare_candies : int;  (** At most this many on one miss. *)
  steps : game_steps;
  slot : int;  (** The caught Pokémon's party slot, from 1. *)
}
(** The Rare Candies one miss may use. *)

val live :
  log:(string -> unit) ->
  species:string ->
  max_rare_candies:int ->
  slot:int ->
  candies option
(** {!live_game_steps}' candies; [None] for 0. *)

val calibrate :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  encounter:Rng_miss_calibration.encounter ->
  target:Rng_miss_calibration.target ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?candies:candies ->
  Rng_miss_calibration.correction ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Rolling_calibrator.t * Frlg_rng.Rolling_calibrator.estimate option
(** {!Rng_miss_calibration.report_and_calibrate}, except that [candies] refine a
    miss not yet one state or Pokémon ({!Rng_miss_searcher.determined}) while a
    reachable level can split it; the last or a failed candy, an unread Summary
    or no such level decides. Without [candies], none is used. *)
