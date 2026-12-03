(** Pure stall detector over [core.motion_flow@1] frames.

    Ignores an initial [startup_grace_ms] window while the stick command reaches
    the controller and the character accelerates, then accumulates elapsed
    frame-clock time ([frame.t_ms -. prev_t_ms]) across consecutive valid frames
    whose normalized speed is below [v_min].

    Using the frame timestamp rather than summing [reading.dt_ms] handles both
    [min_dt_ms]-skipped frames and [SentResults]-deduplicated frozen frames
    where the client carries forward the last held reading while [frame.t_ms]
    advances. Any valid moving frame resets the stall timer; invalid frames
    (warm-up, fades, cuts, missing probe) pause it without tripping it. *)

type config = {
  r_min : float;
      (** Minimum correlation peak response in [0..1] for a valid frame. *)
  v_min : float;
      (** Minimum normalized speed (picture units per second) to count as
          moving. *)
  startup_grace_ms : float;
      (** Initial elapsed ms from the first frame to ignore before checking for
          stalls. *)
  stall_window_ms : float;
      (** Consecutive elapsed ms of valid slow frames required to report
          {!Stalled}. *)
}
(** Thresholds and debounce windows for stall detection. *)

val config :
  r_min:float ->
  v_min:float ->
  startup_grace_ms:float ->
  stall_window_ms:float ->
  (config, string) result
(** Validates and builds a {!config}. Returns [Error] when any field is
    non-finite, [r_min] is outside [0..1], [v_min] or [startup_grace_ms] is
    negative, or [stall_window_ms] is non-positive. *)

(** Result of feeding one frame into the stall detector. *)
type status =
  | Grace  (** Still within [startup_grace_ms] of the leg's first frame. *)
  | Moving of Reader.sample
      (** Valid frame at or above [v_min]; stall timer was reset to [0]. *)
  | Slow of { sample : Reader.sample; stalled_ms : float }
      (** Valid frame below [v_min], accumulating toward [stall_window_ms]. *)
  | Paused of { reason : Reader.invalid_reason; stalled_ms : float }
      (** Invalid frame; stall timer is held without advancing or resetting. *)
  | Stalled of { sample : Reader.sample; stalled_ms : float }
      (** Valid frame below [v_min] and accumulated stall time reached
          [stall_window_ms]. *)

type t
(** Immutable detector state across frames of one walk leg. *)

val create : config -> t
(** A fresh detector with no frames seen yet. *)

val reset : t -> t
(** Clears the detector's clock and accumulated stall time, keeping its
    {!config}. *)

val stalled_ms : t -> float
(** Accumulated consecutive stall time in ms. *)

val is_stalled : status -> bool
(** [true] for {!Stalled}, [false] otherwise. *)

val step : t -> t_ms:float -> Reader.reading -> t * status
(** Advances the detector by one frame at daemon timestamp [t_ms] with an
    already-read {!Reader.reading}. *)

val update : t -> probe_id:string -> Wire.frame -> t * status
(** Reads [probe_id] from [frame] using the detector's [r_min] and advances the
    detector with [frame.t_ms]. *)
