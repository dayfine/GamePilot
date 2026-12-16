(** The live {!Egg_pickup_phase.game_steps} and its target, as the fork's
    [EggRng] builds them
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]). *)

val target_of :
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  (Egg_pickup_phase.target * Frlg_rng.Rng_timings.calibrations, string) result
(** The pickup target from a plan: the table's rows {!Egg_seed_id.seed_radius}
    each side of the pickup seed, {!Egg_seed_id_steps.pond_rare_candies}
    candies, and the plan's pickup calibrations. *)

val live_game_steps :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  party:int ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  Egg_pickup_phase.game_steps
(** The live steps for the pickup side, [party] strong before the egg: the timed
    talk, the seed ID from the man with the catch into slot [party + 2], and the
    egg found by its summary. *)

val egg_slot : log:(string -> unit) -> unit -> int option
(** The first party slot (1-based) whose summary shows an egg
    ({!Party_species.egg}). *)
