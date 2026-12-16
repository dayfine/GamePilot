(** A place known by key frames: reference pictures taken there, each matched to
    the frame by [core.keyframe_match@1] (SIFT features, a similarity fitted to
    them), and the windows the fits must fall in. The daemon measures; the
    thresholds are here, from the plan. A walk's ["end": "keyframe"] stops when
    the gate holds on [frames] readings in a row; a ["keyframe_pose"] step fails
    unless it holds while standing. GamePilot's own: the fork walks Area Zero by
    a trained object detector's landmarks. *)

type window = { low : float; high : float }
(** An inclusive range. *)

type reference = {
  image : string;  (** the picture's file under the SV landmark assets *)
  min_inliers : int;  (** at least this many RANSAC inliers *)
  scale : window option;  (** frame to reference scale; [None]: any *)
  yaw_deg : window option;
      (** the frame's heading against the reference's, {!yaw_deg}; [None]: any
      *)
}
(** One key frame and what its fit must show. *)

type t = { references : reference list; frames : int }
(** All references must hold, on [frames] distinct readings in a row (the walk's
    stop; a pose check needs one). *)

type hit = {
  inliers : int;
  dx : float;  (** picture widths, as the probe reports *)
  dy : float;
  scale : float;
  rot : float;
}
(** One reference's fit on one frame, as [core.keyframe_match@1] reports it. *)

val focal_widths : float
(** The game camera's focal length in picture widths: 367 px at 640 wide,
    measured on Area Zero frames. *)

val yaw_deg : hit -> float
(** [atan (dx / focal)] in degrees: positive when the frame's centre lands right
    of the reference's, the camera turned right of the reference's heading. *)

val reference_holds : reference -> hit -> bool
(** The fit has enough inliers and lies in the reference's windows. *)

val holds : t -> hit list -> bool
(** Every reference holds on its hit (one per reference, in order). *)

val check : t -> (t, string) result
(** [Error] for no reference, more than 8, a negative [min_inliers], a window
    whose low end is above its high, or [frames] below 1. *)

type streak
(** Distinct readings in a row on which the gate held. *)

val no_streak : streak
(** No reading yet. *)

val step : t -> streak -> hit list -> streak
(** The streak after a frame's reading; a reading equal to the last one is the
    same evaluation repeated (the daemon skips frames by [min_dt_ms]) and
    changes nothing. *)

val reached : t -> streak -> bool
(** The gate held on [frames] readings in a row. *)

val hits_text : hit list -> string
(** Each fit's inliers, scale and yaw, for the log and a failure. *)

val to_string : t -> string
(** The references' images and windows, for a plan's summary. *)
