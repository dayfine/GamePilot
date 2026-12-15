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

val read_egg :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  unit ->
  Egg_held_phase.hatched
(** The hatched Pokémon's Summary in [slot]: the star, its reading, or unread.
*)

val candies :
  log:(string -> unit) ->
  species:string ->
  slot:int ->
  Egg_calibration_refine.game_steps
(** Rare Candies on [slot] and its Summary read again ({!Rng_candy_refinement}).
*)

val base_stats : Egg_rng_plan.plan -> Frlg_rng.Base_stats.entry option
(** The egg species' base stats, [None] when the table lacks them. *)

val egg_search :
  log:(string -> unit) ->
  Egg_rng_plan.plan ->
  Frlg_rng.Base_stats.entry option ->
  held:Frlg_rng.Egg_miss_search.window ->
  pickup:Frlg_rng.Egg_miss_search.window ->
  Frlg_rng.Rng_miss_search.observation ->
  Frlg_rng.Egg_miss_search.hit list
(** The fork's [get_egg_search_results] on our egg searcher, with the plan's
    parents' IVs (inherited stats free without them); no hits without base
    stats. *)

val indistinguishable :
  Egg_rng_plan.plan ->
  Frlg_rng.Base_stats.entry option ->
  Frlg_rng.Egg_miss_search.hit list ->
  bool
(** {!Egg_calibration_refine.indistinguishable} with the plan's parents' IVs;
    [true] without base stats. *)

val hatch :
  log:(string -> unit) -> Egg_rng_plan.plan -> on_steps:(int -> unit) -> bool
(** The fork's MINUS press onto the bike, then {!Egg_hatch_ride.ride} for the
    plan's steps. *)

val show_counters :
  Egg_rng_plan.plan ->
  Frlg_rng.Egg_calibration.side ->
  Wire.Watch.counter list ->
  unit
(** {!Watch_report.counters}, with the side's boot offset (the console's plus
    the side's) last. *)

val pond_search :
  Egg_rng_plan.plan ->
  seed:int ->
  advance:int ->
  (Frlg_rng.Rng_timings.frame_model * Rng_miss_searcher.target, string) result
(** The pond seed ID's frame model and search target around [seed] (the plan's
    table, the seed's delay, [advance] the side's); an error when the table
    lacks the seed or the frame model is unknown. *)

val pond_seed_id :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  walk:Egg_pond_walk.leg list ->
  from_last:int ->
  party:int ->
  started:float ref ->
  Egg_rng_plan.plan ->
  seed:int ->
  advance:int ->
  unit ->
  (Egg_seed_id.outcome, string) result
(** {!Egg_seed_id_steps.identify} on {!pond_search}'s inputs; [started]: the
    clock as the blind presses ended. *)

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
