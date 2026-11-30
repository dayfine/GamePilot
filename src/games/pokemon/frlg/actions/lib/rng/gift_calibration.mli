(** A gift hunt's Switch calibration across attempts: the offsets the next
    attempt uses, moved after each miss by {!Frlg_rng.Rolling_calibrator}, the
    calibrator wild RNG uses. It is the port of the fork's [get_calibrations]
    (Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp), which the fork's
    gift program (PokemonFRLG_GiftRng.cpp) calls after each miss: the mean over
    the last 10 misses, with that calibrator's documented differences. *)

type t
(** The rolling window and the offsets the next attempt uses. *)

val start :
  ?saved_csf_offset:float ->
  frame_model:string ->
  boot_offset_ms:int ->
  ingame_offset:int ->
  unit ->
  t
(** An empty window at the plan's offsets. The CSF offset is [saved_csf_offset]
    (the console's saved one), else [ingame_offset]'s parity
    ({!Wild_rng_plan.parity_csf_offset}; 0 for an unknown [frame_model]). *)

val boot_offset_ms : t -> int
(** The boot offset in ms the next attempt uses. *)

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
  t ->
  Frlg_rng.Rng_miss_search.observation ->
  t
(** Reports a non-shiny claim's miss
    ({!Rng_miss_calibration.report_and_calibrate} with its [Rolling] correction)
    and returns the offsets for the next attempt; [t] unchanged when no hit is
    found or the miss is an outlier. *)
