(** How a frame model is shifted by a run's timing offsets before a target
    search: the boot offset onto its fixed seed offset, the in-game offset and
    CSF offset into {!Frlg_rng.Rng_timings.calibrations}. Moved unchanged from
    {!Wild_rng_plan}; shared by the wild, static, gift and egg RNG plans. *)

val calibrated_model :
  boot_offset_ms:int ->
  ingame_offset:int ->
  ?csf_offset:float ->
  Frlg_rng.Rng_timings.frame_model ->
  Frlg_rng.Rng_timings.frame_model * Frlg_rng.Rng_timings.calibrations
(** Applies [boot_offset_ms] directly to [model.fixed_seed_offset_ms] for
    millisecond-accurate seed stepping and builds
    {!Frlg_rng.Rng_timings.calibrations}: [csf_offset] (default
    {!parity_csf_offset}) and the in-game wait's [ingame_offset] less it. *)

val parity_csf_offset :
  ingame_offset:int -> Frlg_rng.Rng_timings.frame_model -> float
(** The CSF offset before any half-frame bump: [ingame_offset]'s odd parity as
    one frame on 2-advance/frame consoles (the Switch), else 0. *)
