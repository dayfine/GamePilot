(** The blind presses of one static RNG attempt, from the reset to the battle:
    the title and continue presses ({!Wild_rng_steps.title_presses}), then the
    presses that start the encounter, chosen by its {!trigger}.

    Ported from the static encounter's, the Poké Flute Snorlax's, Ho-Oh's,
    Mewtwo's and the roaming legendary's presses in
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
  | Talk_then_a
      (** Talk to the Pokémon with no Start menu hold, then the timed A on its
          cry line, which starts the battle (Mewtwo). *)
  | Give_sapphire
      (** Celio's lines after he is given the Sapphire, the last A timed: it
          releases the roaming legendary, met later in the wild
          ({!Roamer_search}). *)

val timing :
  trigger ->
  Frlg_rng.Rng_timings.frame_model ->
  seed_delay_ms:int ->
  advances:int ->
  use_teachy_tv:bool ->
  Frlg_rng.Rng_timings.calibrations ->
  (Frlg_rng.Rng_timings.t, string) result
(** The [trigger]'s waits: {!Frlg_rng.Rng_timings.static},
    {!Frlg_rng.Rng_timings.snorlax}, {!Frlg_rng.Rng_timings.hooh},
    {!Frlg_rng.Rng_timings.mewtwo} or {!Frlg_rng.Rng_timings.roamer}. *)

val press_sequence : trigger -> Frlg_rng.Press_sequence.t
(** The calibration's press sequence that learns the [trigger]'s in-game offset.
*)

val roaming : trigger -> bool
(** Whether the [trigger] makes a roaming legendary, whose IVs the game keeps
    only one byte of ({!Frlg_rng.Pokemon_generation.pokemon_of_state}). *)

val blind_presses :
  trigger:trigger -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, then the [trigger]'s
    presses up to the timed A that starts the battle at the target advance. *)

val read_trigger : where:string -> Json_field.obj -> (trigger, string) result
(** An action's optional ["trigger"]: ["talk"] (the default), ["poke_flute"],
    ["walk_up"] or ["talk_then_a"]; {!Give_sapphire} comes from a roamer's
    target. *)
