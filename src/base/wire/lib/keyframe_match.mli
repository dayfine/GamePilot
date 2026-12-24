(** The params and result of [core.keyframe_match@1] (protocol v1.31): where the
    frame sits relative to reference frames of a place, by SIFT features matched
    to each reference and a similarity fitted to them. The daemon judges
    nothing; the program gates on the inliers and the pose. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type box = { x : float; y : float; w : float; h : float }
(** A picture-relative box, 0..1. *)

type params = {
  references : string list;
      (** 1..8 [probe.upload_template] hashes of whole game pictures *)
  exclude : box list;  (** boxes left out of the probe's box, frame and refs *)
  work_width : int;  (** width both are resized to, 64..1920, default 640 *)
  features : int;  (** SIFT features per image, default 1500 *)
  ratio : float;  (** Lowe's ratio test, in (0, 1), default 0.75 *)
  ransac_px : float;  (** RANSAC threshold in work pixels, default 6 *)
  min_dt_ms : float;  (** frames closer than this to the last are skipped *)
}
(** Settings for a [core.keyframe_match@1] probe. *)

type hit = {
  inliers : int;
  dx : float;
      (** where the frame's centre lands in the reference, less its centre, as a
          share of the picture's width *)
  dy : float;  (** the same, as a share of its height *)
  scale : float;
      (** frame to reference; above 1 when the reference is nearer *)
  rot : float;  (** degrees *)
}
(** One reference's fit; all zero when none fits. *)

type t = hit list
(** One hit per reference, in the params' order. *)

val params :
  ?exclude:box list ->
  ?work_width:int ->
  ?features:int ->
  ?ratio:float ->
  ?ransac_px:float ->
  ?min_dt_ms:float ->
  string list ->
  (params, string) result
(** Validated params for these references; [Error] for a value the daemon
    refuses. *)

val unit_box : box -> bool
(** Whether the box has a size and lies in the picture. *)

val box_of_json : string -> json -> (box, string) result
(** Decodes a box; [what] names it in an [Error]. *)

val json_of_box : box -> json
(** Encodes a box as {!box_of_json} reads it. *)

val params_of_json : string -> json -> (params, string) result
(** Decodes the settings from a probe object; [what] names it in an [Error]. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** Decodes a [core.keyframe_match@1] result object. *)

val to_json : t -> json
(** Encodes a [core.keyframe_match@1] result object, [kind] included. *)
