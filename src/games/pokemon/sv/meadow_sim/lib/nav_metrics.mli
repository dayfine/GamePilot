(** Navigation quality metrics derived from a simulated walk's trajectory:
    smoothness / jitteriness, pause time, and effective velocity. *)

type sample = { at : Meadow_geometry.vec; dt_ms : float }
(** One simulation step's player position and duration. *)

type t = {
  total_s : float;  (** Total walk duration, in seconds. *)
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

type human_baseline = {
  total_s : float;  (** Human playthrough duration for the segment (s). *)
  reversals : float;  (** Human direction reversals (>= 10 deg) on the route. *)
  pause_s : float;  (** Human stationary time (s). *)
  jitter_deg_per_s : float;  (** Human mean heading-change rate (deg/s). *)
}
(** Reference human/video performance for XTM comparison. *)

type xtm = {
  time_xtm : float;  (** [total_s / baseline.total_s] (1.0x = human speed). *)
  turns_xtm : float;
      (** [direction_reversals / baseline.reversals] (>1.0 = more turns). *)
  pause_xtm : float;  (** [pause_s / baseline.pause_s]. *)
  jitter_xtm : float;  (** [jitter_deg_per_s / baseline.jitter_deg_per_s]. *)
}
(** Times-human (XTM) ratios; lower is smoother/faster. *)

val of_samples : start:Meadow_geometry.vec -> sample list -> t
(** Compute metrics from chronological [sample]s starting at [start]. *)

val xtm : baseline:human_baseline -> t -> xtm
(** Compare a run's metrics against a human/video baseline. *)

val summary_text : t list -> string
(** One-line median/mean summary across a batch of runs. *)

val xtm_summary_text : baseline:human_baseline -> t list -> string
(** One-line median/mean XTM summary against [baseline]. *)
