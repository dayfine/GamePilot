(** Pure reader for [core.motion_flow@1] probe results: extracts a probe's
    reading from a {!Wire.frame}, filters warm-up and low-response frames,
    normalizes displacements to per-second rates, and computes compass travel
    headings.

    Heading convention matches GamePilot's left-stick convention
    ([Stick_tilt.toward]): degrees in [0 <= deg < 360] clockwise from north/up
    ([0] = up/north, [90] = right/east, [180] = down/south, [270] = left/west).
    Because the daemon reports image-content motion ([dx > 0] right, [dy > 0]
    down), player travel is opposite to image flow: [atan2 (-dx) dy]. *)

type sample = {
  speed_per_s : float;
      (** Median per-cell displacement magnitude normalized to picture units per
          second ([speed * 1000 / dt_ms]). *)
  heading_deg : float option;
      (** Apparent player travel heading in [0 <= deg < 360] degrees clockwise
          from north/up, or [None] when the median flow vector is near zero. *)
  dx_per_s : float;
      (** Median horizontal image shift in picture units per second ([> 0] image
          moving right, player moving left). *)
  dy_per_s : float;
      (** Median vertical image shift in picture units per second ([> 0] image
          moving down, player moving up). *)
  div_per_s : float;
      (** Radial divergence in picture units per second ([> 0] expanding /
          moving forward into a 3D scene). *)
  response : float;  (** Median phase-correlation peak response in [0..1]. *)
  coherence : float;  (** Directional agreement across cells in [0..1]. *)
  dt_ms : float;
      (** Daemon-reported interval in ms between the two frames compared by the
          probe. *)
}
(** Normalized optical-flow measurement from one valid frame. *)

(** Why a frame did not yield a valid motion-flow sample. *)
type invalid_reason =
  | Missing_probe
      (** The probe id was absent from the frame or had another probe kind. *)
  | Warm_up
      (** The probe's [dt_ms] was non-positive or non-finite (e.g. first frame
          after subscribe, load_state, or reset). *)
  | Low_response
      (** The probe's correlation [response] was below [r_min] (e.g. black fade,
          scene cut, or untextured menu). *)

(** Outcome of reading one frame's motion-flow probe. *)
type reading =
  | Valid of sample  (** Frame passed validity checks and was normalized. *)
  | Invalid of invalid_reason
      (** Frame should be ignored rather than counted as a stall or slide. *)

val probe : Wire.frame -> string -> Wire.Motion_flow.t option
(** [probe frame id] returns the [core.motion_flow@1] result for [id] in
    [frame], or [None] when absent or of another probe kind. *)

val normalize_deg : float -> float
(** Wraps an angle in degrees into [0 <= deg < 360]. *)

val angular_diff_deg : float -> float -> float
(** Shortest unsigned angular difference in [0..180] degrees between two
    headings, handling [0]/[360] wrap-around. *)

val heading_deg_of_flow : dx:float -> dy:float -> float option
(** Travel heading in [0 <= deg < 360] degrees clockwise from north/up for an
    image-content shift [(dx, dy)] ([dx > 0] right, [dy > 0] down), or [None]
    when the vector norm is below the noise floor or non-finite. *)

val of_flow : r_min:float -> Wire.Motion_flow.t -> reading
(** Validates and normalizes a [core.motion_flow@1] result against [r_min]. *)

val read : r_min:float -> Wire.frame -> string -> reading
(** Extracts probe [id] from [frame] and validates it with {!of_flow}. *)
