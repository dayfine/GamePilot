(** The live {!Egg_held_phase.game_steps} and its target, as the fork's [EggRng]
    builds them ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]).
*)

val target_of :
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  commit:Egg_held_phase.commit ->
  (Egg_held_phase.target * Frlg_rng.Rng_timings.calibrations, string) result
(** The held target from a plan: the table's rows {!Egg_seed_id.seed_radius}
    each side, the side's frame model, {!Egg_seed_id_steps.pond_rare_candies}
    candies, and the plan's held calibrations. *)

val live_game_steps :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  party:int ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.target ->
  Egg_held_phase.game_steps
(** The live steps for the held side: the clock read when the blind presses end,
    the seed ID from the door ({!Egg_pond_walk.daycare_to_pond}), Sweet Scent by
    the last member, the catch into slot [party + 1], the egg into [party + 2].
*)
