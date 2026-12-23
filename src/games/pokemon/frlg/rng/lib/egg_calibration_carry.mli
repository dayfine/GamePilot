(** What a new egg target's first reset may start from: the timing offsets the
    console's other targets learned. GamePilot's own: the fork's [EggRng]
    ([PokemonFRLG/Programs/RngManipulation/PokemonFRLG_EggRng.cpp]) starts from
    the player's calibrations.

    Offsets say how late a press lands: the console's and the button sequence's,
    not the target's. Hits are measured against their own target and stay: a
    held one carried over would confirm a frame nobody hit. *)

val offsets :
  Egg_calibration_store.t ->
  Egg_calibration_store.target ->
  Egg_calibration_histories.frame ->
  Rng_calibration_history.calibrations option
(** From the newest other target at the same compatibility (hits read at another
    may name wrong frames) with hits on that side: their resets' mean seed
    offset and the CSF and in-game offsets that would have put them, on average,
    on that target. [None] when there is none. *)
