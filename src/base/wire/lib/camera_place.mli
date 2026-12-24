(** The params and result of [core.camera_place@1] (protocol v1.34): where the
    camera that took a picture stands in uploaded maps of 3D points. The daemon
    judges nothing; the program gates on the counts, the spread and the maps'
    agreement. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type params = {
  maps : string list;  (** 1..8 [probe.upload_point_map] hashes *)
  exclude : Keyframe_match.box list;  (** boxes left out of the probe's box *)
  focal : float;  (** focal length as a share of the picture's width *)
  work_width : int;  (** the picture's width in work pixels, 64..1920 *)
  features : int;  (** most SIFT features kept *)
  contrast : float;  (** SIFT's contrast threshold *)
  edge : float;  (** SIFT's edge threshold *)
  clahe : float;  (** the contrast equalization's clip limit *)
  ratio : float;  (** Lowe's ratio test, in (0, 1) *)
  ransac_px : float;  (** RANSAC threshold of the first camera, work pixels *)
  guide_px : float list;
      (** 1..8 rounds: how far from where the camera shows a point its feature
          is looked for, work pixels *)
  guide_distance : float;  (** farthest descriptor such a feature may have *)
  inlier_px : float;  (** misfit under which a point counts as seen *)
  min_dt_ms : float;  (** pictures closer than this to the last are skipped *)
}
(** Settings for a [core.camera_place@1] probe. *)

type camera = {
  x : float;  (** right *)
  y : float;  (** down *)
  z : float;  (** ahead *)
  yaw : float;  (** degrees, right positive *)
  tilt : float;  (** degrees, down positive *)
}
(** A camera in the map's own axes and units: yaw 0 looks along the map's [z],
    yaw 90 along its [x]. *)

type hit = {
  camera : camera;
  inliers : int;  (** points seen within [inlier_px] of where it shows them *)
  matched : int;  (** first matches one camera explains *)
  rival : int;
      (** the most first matches another camera explains among those this one
          does not *)
  roll : float;
      (** degrees the first camera was rolled; 0 for a camera that never rolls
      *)
  sd : camera;
      (** standard deviations from the matches' scatter, without the map's own
          error. Can be far too small when only far scenery is in view: never
          trust it alone. *)
}
(** The camera one map gives. *)

type t = { seq : int; t_ms : float; hits : hit option list }
(** The place of the picture [seq], taken at [t_ms]: one hit per map in the
    params' order, [None] where no camera fits. *)

val params :
  ?exclude:Keyframe_match.box list ->
  ?work_width:int ->
  ?features:int ->
  ?contrast:float ->
  ?edge:float ->
  ?clahe:float ->
  ?ratio:float ->
  ?ransac_px:float ->
  ?guide_px:float list ->
  ?guide_distance:float ->
  ?inlier_px:float ->
  ?min_dt_ms:float ->
  focal:float ->
  string list ->
  (params, string) result
(** Validated params for these maps, the daemon's defaults for the rest; [Error]
    for a value the daemon refuses. *)

val params_of_json : string -> json -> (params, string) result
(** Decodes the settings from a probe object; [what] names it in an [Error]. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** Decodes a [core.camera_place@1] result object. *)

val to_json : t -> json
(** Encodes a [core.camera_place@1] result object, [kind] included. *)
