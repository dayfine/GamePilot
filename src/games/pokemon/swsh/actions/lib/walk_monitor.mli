(** Motion-flow stall and wall-slide monitor for one stick-walk leg. *)

type motion_frame = {
  at_ms : float;  (** Daemon timestamp of the frame, in milliseconds. *)
  flow : Wire.Motion_flow.t option;
      (** Raw [core.motion_flow@1] reading on this frame, if present. *)
}
(** One frame observed while holding a stick direction. *)

type config = {
  stall : Motion_flow.Stall_detector.config;
      (** Thresholds and debounce windows for stall detection. *)
  wall_slide : Motion_flow.Wall_slide_detector.config option;
      (** Optional wall-slide detector settings, active when wall-slide
          detection is enabled for the leg. *)
}
(** Motion-flow stall and wall-slide settings for a walk. *)

val default_config : config
(** Default SwSh motion-flow thresholds for timed overworld walks. *)

type t
(** Per-leg stall and wall-slide detector state. *)

val create :
  config:config ->
  stall_check:bool ->
  detect_wall_slide:bool ->
  leg_index:int ->
  heading_deg:float ->
  t
(** Start monitoring one leg at [leg_index] walking along [heading_deg]. With
    [stall_check] [false] the monitor still reads every frame for its
    diagnostics but never reports a stall, and counts the whole hold as
    progress: in a fixed-camera room where only the player sprite moves, the
    flow reads the walking player as stalled. *)

val step : t -> motion_frame -> bool
(** Feed one incoming frame to the detectors. Returns [true] when the leg has
    stalled and the stick hold should be cancelled (never without the stall
    check). *)

val elapsed_ms : t -> int option
(** Elapsed milliseconds since the first frame seen by this monitor, or [None]
    if no frame has been observed yet. *)

val progress_ms : t -> int option
(** Elapsed milliseconds spent making forward progress (not stalled, paused, or
    spinning > 90 deg off-axis as during a battle intro; without the stall
    check, every millisecond held), or [None] if no frame has been observed yet.
*)

val slide_heading_deg : t -> float option
(** Observed movement heading from the most recent wall-slide event, if any. *)

val flush_logs : (string -> unit) -> t -> unit
(** Emit any queued wall-slide diagnostic messages outside [race] and clear the
    queue. *)

val format_stall : label:string -> t -> motion_frame -> string
(** Format a human-readable stall or wall-arrival diagnostic line for [frame].
*)
