(** Probe results: what each probe measured on one frame, the [probes] object
    that carries them by probe id, and the [frame] notification's params. Moved
    unchanged out of {!Probe}, which keeps the specs a client subscribes. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a [frame]'s params or one probe's result. *)

type rgb = { r : float; g : float; b : float }
(** A colour measured over many pixels, each channel on 0..255 (fractional, as a
    mean or a deviation is). *)

(** What one probe measured on one frame, by its kind. *)
type probe_result =
  | Color_stats of { mean : rgb; stddev : rgb }
      (** [core.color_stats@1]: the box's mean colour and its standard deviation
          per channel *)
  | Template_match of { score : float; x : float; y : float }
      (** [core.template_match@1]: the best placement's difference from the
          template (0 = identical, lower is better) and its top-left corner,
          normalized to the game picture *)
  | Template_ncc of { score : float; x : float; y : float }
      (** [core.template_ncc@1]: the best placement's grayscale normalized
          cross-correlation ([-1..1], higher is better) and its top-left corner,
          normalized to the game picture *)
  | Color_count of { fraction : float; mean : rgb option }
      (** [core.color_count@1]: the box's pixels in range over all its pixels,
          and the mean of those in range ([None] when there are none) *)
  | Line_shares of Line_shares.t  (** [core.line_shares@1] *)
  | Find of { blobs : Blob_find.blob list }  (** [core.find@1] *)
  | Gray_pixels of { width : int; height : int; pixels : string }
      (** [core.gray_pixels@1]: the box's pixels as 8-bit grayscale in game
          pixels, row by row ([width * height] bytes) *)
  | Motion_flow of Motion_flow.t
      (** [core.motion_flow@1]: grid phase-correlation optical flow between
          consecutive evaluated frames *)
  | Keyframe_match of Keyframe_match.t
      (** [core.keyframe_match@1]: one fit per reference, in order. *)
  | Camera_place of Camera_place.t
      (** [core.camera_place@1]: the camera in each map, in order. *)
  | Upright_quads of Upright_quads.t
      (** [core.upright_quads@1]: the quads found, the palest level first. *)
  | Ocr of Ocr.t  (** [core.ocr@1]: the line of text read. *)
  | Pixel_shifts of Pixel_shifts.t
      (** [core.pixel_shifts@1]: how far each part of the picture moved. *)
  | Other of json  (** a kind this side does not know, kept verbatim *)

val probes_of_json :
  string -> json -> ((string * probe_result) list, string) result
(** A [probes] object [{id: result}], in its order; [what] names it in errors.
*)

val json_of_probes : (string * probe_result) list -> json
(** A [probes] object, as {!probes_of_json} reads it. *)

type frame = { seq : int; t_ms : float; probes : (string * probe_result) list }
(** One captured frame's measurements: its number [seq] (1, 2, ... in capture
    order), when it was taken on the daemon clock, and its probe results by
    probe id. *)

val frame_of_json : json -> (frame, string) result
(** A [frame] notification's params; its [load] is not part of the frame. *)

val json_of_frame : load:int -> frame -> json
(** A [frame] notification's params, with the daemon's [load] count. *)
