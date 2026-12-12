(** 10-attempt rolling-average RNG timing calibrator.

    Port of the rolling calibration history from
    [PokemonFRLG/Programs/RngManipulation/PokemonFRLG_RngCalibration.cpp]. Where
    it differs: the seed offset is in ms, one boot moving the next by [1 / N];
    outliers are rejected once the window holds a miss of this run; a window may
    start from earlier runs' misses ({!carry}); [ingame_offset] is one
    whole-advance mean; uncertain attempts ride along ({!uncertain}); the fork's
    egg-only CSF-first calibration is not ported. *)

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
          with samples from this run already in the window, and was ignored
          without modifying it. *)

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

val advances_radius : t -> int
(** The fork's [get_advances_radius] (PokemonFRLG_RngCalibration.cpp): how far
    from the target advance a miss is searched, 1024 halved once per miss in the
    window, at least 4. *)

val samples : t -> sample list
(** Accepted samples in the rolling window, newest first. *)

val parity_locked : t -> bool
(** [true] when the target advance looks unreachable on a 2-advance-per-frame
    console: nothing hit it, and the last {!min_parity_lock_samples} samples
    missed by [±1] from offsets that bracket it. *)

val uncertain : t -> Rng_uncertain_history.t
(** The attempts whose miss matched more than one state, not yet in the window
    (empty at first). *)

val with_uncertain : t -> Rng_uncertain_history.t -> t
(** [t] with its uncertain attempts replaced. *)

val reset : t -> t
(** Clears all retained samples, advance observations and uncertain attempts
    while keeping the calibrator's configuration. *)

val carry : t -> sample list -> t
(** [t] reset, its window holding [samples] (newest first) carried from earlier
    runs ({!Rng_miss_history}). A run's first miss that would be an outlier
    drops them and starts the window afresh. *)

val record :
  t ->
  used_boot_offset_ms:int ->
  used_ingame_offset:int ->
  used_csf_offset:float ->
  seed_delta_frames:int ->
  advance_delta:int ->
  outcome
(** Adds the miss's implied offsets to the rolling window (unless an outlier; a
    first miss far from a carried window replaces it, see {!carry}) and returns
    the new {!estimate}: the rounded means, except that a hit on the target
    advance keeps [used_ingame_offset], and the CSF from {!next_csf}. *)

val next_csf : used_csf_offset:float -> advance_delta:int -> float
(** The fork's CSF bump: a miss by one advance moves [used_csf_offset] half a
    frame against it ([-0.5] for [+1], [+0.5] for [-1]), remainder 2 frames
    (keeping its sign, as C's floating remainder); any other miss keeps it. *)
