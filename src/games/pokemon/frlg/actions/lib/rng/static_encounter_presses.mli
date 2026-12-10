(** The blind presses of one static RNG attempt, from the reset to the battle:
    the title and continue presses ({!Wild_rng_steps.title_presses}), then the
    presses that start the encounter, chosen by its {!trigger}.

    Ported from the static encounter's and the Poké Flute Snorlax's presses in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source), with their timings.
*)

(** What starts the encounter. *)
type trigger =
  | Talk
      (** Talk to the Pokémon from inside a Start menu hold, so overworld
          boulders add no advances. *)
  | Poke_flute
      (** Play the Poké Flute to a sleeping Snorlax, with no Start menu hold. *)
  | Walk_up
      (** Step up onto the tile that starts the encounter (Ho-Oh's coord event),
          with no Start menu hold. *)

val timing :
  trigger ->
  Frlg_rng.Rng_timings.frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  Frlg_rng.Rng_timings.calibrations ->
  (Frlg_rng.Rng_timings.t, string) result
(** The [trigger]'s waits: {!Frlg_rng.Rng_timings.static},
    {!Frlg_rng.Rng_timings.snorlax} or {!Frlg_rng.Rng_timings.hooh}. *)

val press_sequence : trigger -> Frlg_rng.Press_sequence.t
(** The calibration's press sequence that learns the [trigger]'s in-game offset.
*)

val blind_presses :
  trigger:trigger -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, then the [trigger]'s
    presses up to the timed A that starts the battle at the target advance. *)
