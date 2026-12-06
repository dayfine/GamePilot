(** Landmarks a free-camera walk aims the camera at: a template of something far
    away (a lit clock, a sign) and where it sits on screen when the camera
    points the way the next leg goes. Measured at 1080p on Shield from the frame
    the route was tuned on. *)

type t = {
  id : string;  (** The probe id. *)
  asset : string;  (** The repository-relative template PNG. *)
  area : Switch.Native_box.t;  (** Where to look for it. *)
  target_x : int;
      (** The template's left edge, in 1920-wide pixels, when the camera is
          aimed. *)
  tolerance_px : int;  (** How far off [target_x] still counts as aimed. *)
}
(** A far landmark's template, where to look for it, and where it sits when the
    camera is aimed. *)

val find : string -> t option
(** The landmark a plan names, e.g. ["crown_tundra_station_clock"]. *)

val probe :
  picture:Wire.box -> t -> hash:Effects.template_hash -> Wire.probe_spec option
(** Match the uploaded template in the landmark's area. *)

val left_px : t -> Effects.measurements -> int option
(** The template's left edge in 1920-wide pixels on this frame, or [None] when
    it does not match well enough to be the landmark. *)
