(** The params and result of [core.pixel_shifts@1] (protocol v1.39): how far
    each part of the picture moved between two pictures. The daemon judges
    nothing; the program decides from each shift's miss. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type vector = float * float * float
(** Along the camera's axes: right, down, ahead. *)

type plane = {
  up : vector;  (** its normal towards the camera, of length 1 *)
  move_per_s : vector;
      (** the camera's way in a second, in its heights above the plane *)
}
(** A flat ground the camera may be passing over. *)

type params = {
  work_width : int;  (** the picture's width in work pixels, 64..640 *)
  step : int;  (** work pixels between two points of the grid, 2..32 *)
  focal : float;  (** focal length as a share of the picture's width *)
  planes : plane list;  (** at most 8 *)
  min_dt_ms : float;  (** pictures closer than this to the last are skipped *)
}
(** Settings for a [core.pixel_shifts@1] probe. *)

type shift = {
  dx : float;  (** right *)
  dy : float;  (** down *)
  miss : float;
      (** how far from the point the way there and back ends; the largest,
          15.94, also stands for a shift that leads out of the picture *)
}
(** Where a point of the newer picture lay in the older one, less where it is,
    in work pixels, to a sixteenth. *)

type t = {
  seq : int;  (** the newer picture *)
  t_ms : float;  (** when it was taken *)
  dt_ms : float;  (** from the older picture to it *)
  cols : int;
  rows : int;
  shifts : shift array;
      (** [cols * rows] of them, row by row; the first lies half a step, rounded
          down, from the left and from the top *)
}
(** The shifts between two pictures. *)

val kind : string
(** ["core.pixel_shifts@1"]. *)

val params :
  ?work_width:int ->
  ?step:int ->
  ?planes:plane list ->
  ?min_dt_ms:float ->
  focal:float ->
  unit ->
  (params, string) result
(** Validated params, the daemon's defaults for those left out; [Error] for a
    value the daemon refuses. *)

val params_of_json : string -> json -> (params, string) result
(** Decodes the settings from a probe object; [what] names it in an [Error]. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (t, string) result
(** Decodes a [core.pixel_shifts@1] result object; [Error] unless there is one
    shift for each point of the grid. *)

val to_json : t -> json
(** Encodes a [core.pixel_shifts@1] result object, [kind] included. *)
