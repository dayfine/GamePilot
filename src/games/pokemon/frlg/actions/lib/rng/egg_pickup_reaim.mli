(** An ["egg_rng"] run that corrects its aim: when the pickup's eggs show the
    save holds another held frame ({!Egg_rng.Held_missed}), a new target is
    searched for from that frame and the run goes on. GamePilot's own: the fork
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) confirms the
    held frame before its pickup phase. *)

val live_game_steps :
  log:(string -> unit) ->
  reset_mode:Rng_reset.mode ->
  Rng_miss_calibration.persistence option ->
  Egg_rng_plan.plan ->
  (Egg_rng.game_steps, string) result
(** The live steps at the plan's own target, on the calibration histories the
    console keeps for that target. An error when the plan has no target. *)

val run :
  log:(string -> unit) ->
  steps_for:(Egg_rng_plan.plan -> (Egg_rng.game_steps, string) result) ->
  Egg_rng_plan.plan ->
  party:int ->
  (Egg_rng.outcome, string) result
(** {!Egg_rng.run}, again on the plan's remaining attempts after each
    {!Egg_rng.Held_missed}; the outcome counts them all. [steps_for] searches
    the plan's target: its error is the run's for the first aim, while a later
    one ends the run as the {!Egg_rng.Held_missed} it followed. *)
