(** The held frame 02-egg-held's commit saved, handed to 03-egg-pickup through
    {!Frlg_rng.Egg_held_commit}. GamePilot's own: the fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) runs both
    phases in one program and keeps the held frame in memory. *)

val record :
  log:(string -> unit) ->
  Egg_history_persistence.t option ->
  Egg_rng_plan.plan ->
  Egg_held_phase.end_ * Egg_held_phase.state ->
  Egg_held_phase.end_
(** The held phase's end; after a {!Egg_held_phase.Committed}, its held frame
    written for the console beside the calibration file and logged. A failure to
    write is logged, the run goes on. Nothing without a console. *)

val correct :
  log:(string -> unit) ->
  Egg_history_persistence.t option ->
  missed:Frlg_rng.Rng_calibration_history.state ->
  found:Frlg_rng.Rng_calibration_history.state ->
  unit
(** After the pickup's eggs showed the save holds [found], not [missed]: the
    console's commit names [found], unverified, its [aim] kept, so the next
    pickup aims at it; and the held histories that hit [missed] keep [found]
    alone, so the next held phase hatches to calibrate before it commits again.
*)

val aim_at_frame :
  Egg_rng_plan.plan ->
  Frlg_rng.Rng_calibration_history.state ->
  verified:bool ->
  Egg_rng_plan.plan
(** The plan pinned to the one held frame a save holds. *)

val with_held_commit :
  options:Run_options.t ->
  Egg_rng_plan.plan ->
  Frlg_rng.Egg_held_commit.t ->
  Egg_rng_plan.plan option
(** A pickup plan aimed at the held frame 02 saved for the same species, by the
    commit's [aim], not the run's; [None] for another phase or species, or when
    the run pins the held frame itself (["held_seed"] or ["held_advance"]). A
    commit not verified marks the plan {!Egg_rng_plan.plan.held_unverified}. *)

val aim :
  log:(string -> unit) ->
  options:Run_options.t ->
  Rng_miss_calibration.persistence option ->
  Egg_rng_plan.plan ->
  Egg_rng_plan.plan
(** The plan {!with_held_commit} the console's saved commit, logged; the plan
    unchanged without a console, a commit or a match. A file that does not read
    is logged. *)
