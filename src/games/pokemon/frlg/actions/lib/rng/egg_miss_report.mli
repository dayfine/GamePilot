(** What a hatched egg's Summary says about the RNG: its nature, gender and Lv5
    stats, the IVs they allow ({!Frlg_rng.Stat_iv_ranges}), and for a timed
    pickup the held and pickup advances near the target that make that egg
    ({!Frlg_rng.Egg_miss_search}). GamePilot's own: the fork's
    [PokemonFRLG_EggRng.cpp] only checks the star. *)

val seed_rows : int
(** Seed-table rows searched each side of each target seed (3). *)

val held_radius : int
(** Held advances searched each side of the held target (64). *)

val pickup_radius : int
(** Pickup advances searched each side of the pickup target (128). *)

val wide_radius : int
(** Advances each side searched when the usual windows match nothing (1024, the
    target seeds alone): widened once, and logged. *)

val windows :
  seeds:int array ->
  Frlg_rng.Egg_target.t ->
  Frlg_rng.Egg_miss_search.window * Frlg_rng.Egg_miss_search.window
(** The held and pickup windows around the target: each target seed and the
    {!seed_rows} rows each side of its first row in [seeds] (the target seed
    alone when it is not in the table). *)

val describe :
  Frlg_rng.Base_stats.entry option ->
  species:string ->
  Frlg_rng.Rng_miss_search.observation ->
  string
(** ["Hatched squirtle: Impish Male Lv5 (20/11/13/9/12/10); IVs HP 12-31, ..."];
    without base stats, nature or stats, the reading alone. *)

val log_hatched :
  log:(string -> unit) ->
  ?timed:Egg_rng_plan.plan * Egg_rng_plan.target ->
  Rng_miss_calibration.summary_miss ->
  unit
(** Logs {!describe}, and for a [timed] pickup the miss search's report (widened
    once if empty), its three nearest pairs, and each side's offsets moved by
    the nearest pair ({!Frlg_rng.Egg_calibration}); untimed, says there is no
    target to search. *)
