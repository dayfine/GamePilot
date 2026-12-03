(** Pure wall-slide detector over [core.motion_flow@1] frames during a
    fixed-camera walk.

    Compares the apparent travel heading from {!Reader.sample} against the
    expected commanded heading (in degrees clockwise from north/up, matching
    [Stick_tilt.toward]). While the player is moving ([speed_per_s >= v_min]),
    consecutive elapsed frame-clock time ([frame.t_ms -. prev_t_ms]) with
    angular error above [max_angle_error_deg] accumulates toward
    [slide_window_ms]. An aligned moving frame resets the timer; invalid frames
    and slow/stalled frames pause it without tripping wall-slide. *)

type config = {
  r_min : float;
      (** Minimum correlation peak response in [0..1] for a valid frame. *)
  v_min : float;
      (** Minimum normalized speed (picture units per second) to judge heading;
          slower frames pause the detector rather than tripping wall-slide. *)
  max_angle_error_deg : float;
      (** Maximum allowed angular error in degrees (in [(0, 180)]) before a
          moving frame counts as off-axis sliding. *)
  startup_grace_ms : float;
      (** Initial elapsed ms from the first frame to ignore while the character
          accelerates onto the commanded heading. *)
  slide_window_ms : float;
      (** Consecutive elapsed ms of off-axis moving frames required to report
          {!Sliding}. *)
}
(** Thresholds and debounce windows for wall-slide detection. *)

val config :
  r_min:float ->
  v_min:float ->
  max_angle_error_deg:float ->
  startup_grace_ms:float ->
  slide_window_ms:float ->
  (config, string) result
(** Validates and builds a {!config}. Returns [Error] when any field is
    non-finite, [r_min] is outside [0..1], [v_min] or [startup_grace_ms] is
    negative, [max_angle_error_deg] is outside [(0, 180)], or [slide_window_ms]
    is non-positive. *)

(** Why a frame paused the wall-slide timer rather than updating it. *)
type pause_reason =
  | Invalid of Reader.invalid_reason
      (** Frame failed motion-flow validity checks (warm-up, fade, missing). *)
  | Slow_or_stationary
      (** Frame was valid but below [v_min] or had no defined heading vector. *)

(** Result of feeding one frame into the wall-slide detector. *)
type status =
  | Grace  (** Still within [startup_grace_ms] of the leg's first frame. *)
  | Aligned of { sample : Reader.sample; angle_error_deg : float }
      (** Moving within [max_angle_error_deg] of the expected heading; slide
          timer was reset to [0]. *)
  | Drifting of {
      sample : Reader.sample;
      angle_error_deg : float;
      sliding_ms : float;
    }
      (** Moving with angular error above [max_angle_error_deg], accumulating
          toward [slide_window_ms]. *)
  | Paused of { reason : pause_reason; sliding_ms : float }
      (** Invalid or slow/stalled frame; slide timer is held without advancing
          or resetting. *)
  | Sliding of {
      sample : Reader.sample;
      angle_error_deg : float;
      sliding_ms : float;
    }  (** Moving off-axis for at least [slide_window_ms]. *)

type t
(** Immutable detector state across frames of one walk leg. *)

val create : config -> expected_heading_deg:float -> t
(** A fresh detector tracking travel against [expected_heading_deg] (wrapped
    into [0 <= deg < 360] degrees clockwise from north/up). *)

val reset : ?expected_heading_deg:float -> t -> t
(** Clears the detector's clock and accumulated slide time, optionally updating
    the expected heading. *)

val expected_heading_deg : t -> float
(** The detector's expected travel heading in [0 <= deg < 360] degrees. *)

val sliding_ms : t -> float
(** Accumulated consecutive off-axis slide time in ms. *)

val is_sliding : status -> bool
(** [true] for {!Sliding}, [false] otherwise. *)

val step : t -> t_ms:float -> Reader.reading -> t * status
(** Advances the detector by one frame at daemon timestamp [t_ms] with an
    already-read {!Reader.reading}. *)

val update : t -> probe_id:string -> Wire.frame -> t * status
(** Reads [probe_id] from [frame] using the detector's [r_min] and advances the
    detector with [frame.t_ms]. *)
