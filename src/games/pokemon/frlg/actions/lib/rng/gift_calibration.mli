(** A gift hunt's Switch calibration across attempts: the offsets the next
    attempt uses, moved after each miss by {!Frlg_rng.Rolling_calibrator}, the
    calibrator wild RNG uses: the mean over the last 10 misses, as the fork's
    gift program (Programs/RngManipulation/PokemonFRLG_GiftRng.cpp) calibrates
    after each miss with PokemonFRLG_RngCalibration.cpp, with that calibrator's
    documented differences. *)

type t
(** The rolling window and the offsets the next attempt uses. *)

val start :
  ?persistence:Rng_miss_calibration.persistence ->
  frame_model:string ->
  boot_offset_ms:int ->
  ingame_offset:int ->
  unit ->
  t
(** The window the console kept ({!Rng_miss_calibration.carried_calibrator};
    empty without [persistence]) at the plan's offsets; the CSF offset the saved
    one, else [ingame_offset]'s parity ({!Wild_rng_plan.parity_csf_offset}; 0
    for an unknown [frame_model]). *)

val boot_offset_ms : t -> int
(** The calibrated boot offset in ms. *)

val attempt_boot_offset_ms : t -> int
(** The boot offset in ms the next attempt presses with: {!boot_offset_ms} plus
    the seed bump while misses are uncertain
    ({!Rng_miss_calibration.attempt_boot_offset_ms}). *)

val ingame_offset : t -> int
(** The in-game offset in advances the next attempt uses (CSF included). *)

val csf_offset : t -> float
(** The CSF offset in frames the next attempt uses. *)

val record :
  log:(string -> unit) ->
  label:string ->
  species:string ->
  target:Rng_miss_calibration.target ->
  ?persistence:Rng_miss_calibration.persistence ->
  ?max_rare_candies:int ->
  ?slot:int ->
  t ->
  Frlg_rng.Rng_miss_search.observation ->
  t
(** Reports a non-shiny claim's miss ({!Rng_candy_refinement.calibrate}: up to
    [max_rare_candies], default 0, on the claim in [slot]) and returns the
    offsets for the next attempt; the offsets unchanged when nothing was
    committed (no hit, an outlier, or a miss kept uncertain). *)
