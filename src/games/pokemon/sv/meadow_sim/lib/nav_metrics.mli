(** Navigation quality metrics derived from a simulated walk's trajectory:
    smoothness / jitteriness, pause time, and effective velocity. *)

type sample = { at : Meadow_geometry.vec; dt_ms : float }
(** One simulation step's player position and duration. *)

type t = {
  jitter_deg_per_s : float;
      (** Mean rate of travel-heading change while moving (deg/s). *)
  direction_reversals : int;
      (** Left-right reversals of travel heading (>= 10 deg each way). *)
  pause_ms : float;
      (** Total walk time spent stationary (turns, scans, waits, wedges). *)
  pause_ratio : float;
      (** Share of total walk time spent paused ([pause_ms / total_ms]). *)
  pauses : int;  (** Distinct stationary intervals of at least 100 ms. *)
  path_length : float;
      (** Total ground distance walked, in seconds of full-speed running. *)
  net_distance : float;  (** Straight-line displacement from start to end. *)
  effective_speed : float;
      (** [net_distance / total_s]: fraction of full run speed achieved toward
          the endpoint after pauses, detours and zig-zags. *)
  detour_ratio : float;
      (** [path_length / net_distance]: 1.0 for a straight path. *)
}
(** Per-run navigation quality metrics. *)

val of_samples : start:Meadow_geometry.vec -> sample list -> t
(** Compute metrics from chronological [sample]s starting at [start]. *)

val summary_text : t list -> string
(** One-line median/mean summary across a batch of runs. *)
