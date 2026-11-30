(** 10-attempt rolling-average RNG timing calibrator.

    Port of the 10-attempt rolling calibration history from
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source).

    Deliberate differences from the C++:
    - Seed calibration is tracked in milliseconds ([boot_offset_ms]) using
      {!Rng_timings.switch}'s frame duration ([1000.0 / 59.999977 ≈ 16.6667 ms])
      rather than fractional seed-table frame indices, so one cold-boot jitter
      spike nudges the next attempt by [1 / N] instead of jumping 100%.
    - Extreme outliers ([abs seed_delta_frames > max_seed_delta_frames] or
      [abs advance_delta > max_advance_delta]) are rejected so a Summary OCR
      misread cannot poison the rolling window, but only once the window holds a
      sample: the fork rejects none, and a fresh run's first miss may rightly be
      large (console B's first Dratini miss, 2026-11-30, was +108 advances), so
      rejecting it would stall the run on stale offsets.
    - [ingame_offset] is averaged as a single combined advance offset, rounded
      to a whole advance (it is persisted as one); the fork's CSF offset is
      ported as {!estimate}[.csf_offset] (its half-frame bump after a miss by
      one advance), and the in-game wait gets the total less it.
    - The fork's CSF-first calibration (move the CSF by the whole miss, up to 2
      frames) is not ported: only its egg routines use it. *)

type sample = {
  implied_boot_offset_ms : float;
      (** Implied ideal [boot_offset_ms] for this attempt:
          [float_of_int used_boot_offset_ms -. float_of_int seed_delta_frames *.
           frame_duration_ms]. *)
  implied_ingame_offset : int;
      (** Implied ideal [ingame_offset] for this attempt:
          [used_ingame_offset - advance_delta]. *)
}
(** One accepted calibration observation in the rolling window. *)

type estimate = {
  boot_offset_ms : int;
      (** Rounded mean of [implied_boot_offset_ms] across the rolling window. *)
  ingame_offset : int;
      (** Rounded mean of [implied_ingame_offset] across the rolling window (the
          total advance calibration, CSF included); kept as used when the miss
          hit the target advance. *)
  csf_offset : float;  (** The next CSF offset in frames, from {!next_csf}. *)
  sample_count : int;
      (** Number of samples currently in the rolling window ([1..max_history]).
      *)
}
(** Next timing offsets computed from the rolling window. *)

type t
(** Immutable rolling calibration history capped at [max_history] samples. *)

(** Result of feeding one miss observation into {!record}. *)
type outcome =
  | Accepted of { state : t; estimate : estimate }
      (** Observation was within outlier bounds; [state] holds the updated
          rolling window and [estimate] gives the new rounded means. *)
  | Rejected_outlier of { seed_delta_frames : int; advance_delta : int }
      (** Observation exceeded {!max_seed_delta_frames} or {!max_advance_delta}
          with samples already in the window, and was ignored without modifying
          it. *)

val max_history_length : int
(** Default rolling window cap ([10]). *)

val max_seed_delta_frames : int
(** Maximum accepted [abs seed_delta_frames] ([30]); larger misses are rejected
    as outliers. *)

val max_advance_delta : int
(** Maximum accepted [abs advance_delta] ([50]); larger misses are rejected as
    outliers. *)

val min_parity_lock_samples : int
(** Minimum number of recent samples ([3]) required to declare a parity lock. *)

val default_frame_duration_ms : float
(** Frame duration in ms used to convert [seed_delta_frames] to milliseconds
    ({!Rng_timings.switch}[.frame_duration_ms], [≈ 16.6667 ms]). *)

val create :
  ?max_history:int ->
  ?frame_duration_ms:float ->
  ?max_seed_delta:int ->
  ?max_advance_delta:int ->
  unit ->
  t
(** Creates an empty rolling calibrator with configurable window cap (clamped to
    at least [1]), frame duration, and outlier thresholds. *)

val empty : t
(** Empty rolling calibrator with default settings ([max_history = 10], Switch
    frame duration, outlier bounds [30] frames / [50] advances). *)

val count : t -> int
(** Number of accepted samples currently retained in the rolling window. *)

val samples : t -> sample list
(** Accepted samples in the rolling window, newest first. *)

val parity_locked : t -> bool
(** [true] when the target advance appears unreachable on a 2-advance-per-frame
    console: no sample in the window has hit the target seed and advance
    ([seed_delta_frames = 0 && advance_delta = 0]; an off-seed
    [advance_delta = 0] hit does not clear parity lock), at least
    {!min_parity_lock_samples} recent samples all missed by [±1] advance, and
    the used [ingame_offset] values bracket both sides (every [-1] observation
    used an [ingame_offset] less than or equal to every [+1] observation,
    catching both adjacent-offset bracketing and same-offset straddling). *)

val reset : t -> t
(** Clears all retained samples and advance observations while keeping the
    calibrator's configuration. *)

val record :
  t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  seed_delta_frames:int ->
  advance_delta:int ->
  outcome
(** Validates the miss deltas against the outlier bounds (any miss is accepted
    into an empty window), adds the implied ideal offsets to the rolling window
    (dropping the oldest sample once the window exceeds [max_history]), and
    returns the new {!estimate}: the rounded means, except that a miss on the
    target advance ([advance_delta = 0]) keeps [used_ingame_offset], and the CSF
    as {!next_csf} bumps it. *)

val next_csf : used_csf_offset:float -> advance_delta:int -> float
(** The fork's CSF bump: a miss by one advance moves [used_csf_offset] half a
    frame against it ([-0.5] for [+1], [+0.5] for [-1]), remainder 2 frames
    (keeping its sign, as C's floating remainder); any other miss keeps it. *)
