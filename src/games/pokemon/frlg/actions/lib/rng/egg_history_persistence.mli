(** Where an egg RNG run keeps its calibration histories between runs: the
    console's entry in [switch_rng_calibration.json], under the egg target
    ({!Frlg_rng.Egg_calibration_store}).

    GamePilot's own: the fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) keeps its
    histories in memory for one program run. Each phase loads its side when it
    starts and saves it after each attempt, so a restarted run resumes the
    calibrations the last one learned. *)

type t = {
  path : string option;
      (** The calibration file; [None]: the default one
          ({!Frlg_rng.Switch_rng_calibration.default_path}). *)
  console_id : string;  (** The console the run drives. *)
  saved_entry : Frlg_rng.Switch_rng_calibration.entry option;
      (** The console's entry as the run loaded it. *)
  target : Frlg_rng.Egg_calibration_store.target;  (** The egg aimed at. *)
}
(** One run's place in the file. *)

val make :
  Rng_miss_calibration.persistence ->
  compatibility:Frlg_rng.Egg_search.compatibility ->
  Frlg_rng.Egg_target.t ->
  t
(** The run's console's place for the egg aimed at, from parents of that
    compatibility. *)

val load :
  log:(string -> unit) ->
  t option ->
  Frlg_rng.Egg_calibration_histories.frame ->
  initial:Frlg_rng.Rng_timings.calibrations ->
  Frlg_rng.Egg_calibration_histories.t option
(** That side's saved histories, logged; [initial], the plan's calibrations,
    replace saved ones with no hit behind them. A side with no frame hit starts
    from {!Frlg_rng.Egg_calibration_carry.offsets}, if any, not [initial].
    [None] with nothing saved and nothing carried. *)

val save :
  log:(string -> unit) ->
  t option ->
  Frlg_rng.Egg_calibration_histories.frame ->
  Frlg_rng.Egg_calibration_histories.t ->
  unit
(** That side of the histories into the file
    ({!Frlg_rng.Switch_rng_calibration.record_egg_side}); a failure is logged,
    the run goes on. Nothing with no place. *)

val same_held : t -> t list
(** The places of the saved targets with this one's held frame and
    compatibility, whatever their pickup: 02 and 03 may pick different ones. *)
