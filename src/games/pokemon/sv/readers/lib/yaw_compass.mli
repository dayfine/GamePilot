(** The camera's yaw, integrated from the far band's horizontal shift between
    frames: a [core.motion_flow@1] probe over the band above the horizon (one
    cell), where scenery is far enough that walking adds no parallax and the
    whole shift is the camera turning. A shift of [dx] picture widths is a turn
    of [atan (dx * picture_width_px / focal_px)], to the left when the picture
    moves right.

    New for the Area Zero avoidance (design [SV-Wild-Pokemon-Avoidance.md] §6,
    feature 3); no C++ counterpart. Frames whose correlation is weak (fades, a
    Pokémon filling the band) or whose shift is too large to be one frame's turn
    are skipped and counted, so a caller sees how much of the turn it missed. *)

type config = {
  focal_px : float;  (** The camera's focal length in game pixels. *)
  picture_width_px : float;  (** The game picture's width in game pixels. *)
  min_response : float;
      (** The weakest correlation peak a frame may have to count. *)
  max_step : float;
      (** The largest shift, in picture widths, one frame may count. *)
}
(** The camera and the limits a frame's reading must meet to count. *)

val default_config : config
(** Focal 1400 px on the 1920 px picture, response at least 0.5, at most 0.08
    picture widths (about 6 degrees) a frame: twice a 90 degree/s turn at 30
    frames a second. *)

(** What one frame did to the compass. *)
type step =
  | Turned of float  (** Counted: the frame's turn in degrees, > 0 right. *)
  | Warm_up  (** The probe's first frame ([dt_ms] 0): nothing to count. *)
  | Weak  (** Correlation below [min_response]: skipped. *)
  | Jump  (** Shift over [max_step]: skipped. *)

type t
(** The integrated yaw and how many frames counted. *)

val create : config -> t
(** Yaw 0, no frames seen. *)

val update : t -> Wire.Motion_flow.t -> t * step
(** Counts one far-band reading. *)

val yaw_deg : t -> float
(** The yaw turned since {!create}, degrees, > 0 right (not wrapped). *)

val confidence : t -> float
(** The share of non-warm-up frames that counted, in [0..1]; 1 before any. *)

val skipped : t -> int
(** Frames skipped as {!Weak} or {!Jump}. *)
