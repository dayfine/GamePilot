(** A held hit resumed from an earlier run's saved histories. It counts as the
    fork's hit in memory does: a wrong seed resets, the target seed commits.
    What an egg says of it later is taken up by {!check} in this phase and by
    {!restart} from the pickup's eggs, so a wrong hit is not resumed for ever.
    The fork ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp])
    keeps no histories between runs. *)

module H := Frlg_rng.Rng_calibration_history

val resume :
  log:(string -> unit) ->
  Egg_held_phase_types.target ->
  Egg_held_phase_types.state ->
  Egg_held_phase_types.state
(** When the held history holds the target's seed and advance: the held frame
    counts as hit, {!unconfirmed}. *)

val unconfirmed : Egg_held_phase_types.state -> bool
(** Whether the held hit is an earlier run's and no egg has checked it yet. *)

val reads_wrong_seed :
  Egg_held_phase_types.target ->
  Egg_held_phase_types.state ->
  H.state list ->
  bool
(** Whether an egg on another seed than the target's is hatched though the held
    frame was hit: an {!unconfirmed} hit, and the target's seed among those the
    pond catch fits, or an egg wanted for its IVs. *)

val check :
  log:(string -> unit) ->
  Egg_held_phase_types.state ->
  H.state list ->
  Egg_held_phase_types.state
(** An unconfirmed state after a wrong-seed egg that fits these held frames. One
    within {!Egg_held_phase_types.hit_advances_radius} of where the held hits
    put this reset confirms them; none drops them, the egg's reading in their
    place. No frames: still unconfirmed. *)

val restart :
  log:(string -> unit) ->
  Frlg_rng.Egg_calibration_histories.t ->
  H.state list ->
  Frlg_rng.Egg_calibration_histories.t
(** The histories with this reading, made on their calibrations, as the only
    held one: every older held hit dropped. *)
