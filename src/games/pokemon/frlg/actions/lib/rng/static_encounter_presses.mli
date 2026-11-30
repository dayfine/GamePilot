(** The blind presses of one static RNG attempt, from the reset to the battle:
    the title and continue presses ({!Wild_rng_steps.title_presses}), then the
    presses that start the encounter, chosen by its {!trigger}.

    Ported from [encounter_static_after_delay] and
    [encounter_snorlax_after_delay] in
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_BlindNavigation.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source), with their timings.
*)

(** What starts the encounter. *)
type trigger =
  | Talk
      (** Talk to the Pokémon from inside a Start menu hold, so overworld
          boulders add no advances ([encounter_static_after_delay]). *)
  | Poke_flute
      (** Play the Poké Flute to a sleeping Snorlax, with no Start menu hold
          ([encounter_snorlax_after_delay]). *)

val blind_presses :
  trigger:trigger -> Frlg_rng.Rng_timings.t -> Wire.command list
(** From the reset: {!Wild_rng_steps.title_presses}, then for [Talk] Start to
    open the menu, the in-game wait past
    {!Frlg_rng.Rng_timings.static_fixed_duration_ms}, B to close the menu, A to
    talk to the static Pokémon, and 1 s of A taps to clear the cry dialogue; for
    [Poke_flute] A (200 ms, then 1300 ms) to talk, A (200 ms, then 9800 ms) for
    YES and the tune, A on "woke up!" then the in-game wait past
    {!Frlg_rng.Rng_timings.snorlax_fixed_duration_ms}, and A (200 ms, then 200
    ms) that starts the battle. *)
