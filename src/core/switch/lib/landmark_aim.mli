(** {!Camera_aim} on the Switch: the landmark's template uploaded and matched on
    fresh frames while the right stick taps the camera toward it. Game-agnostic:
    the game gives the template's bytes and its {!Camera_aim.tap_rate}. *)

(** Why the camera is not aimed. *)
type error =
  | Off_picture  (** The landmark's area is not inside the game picture. *)
  | Aim of Camera_aim.error  (** Not seen, or not aimed in time. *)

val error_code : error -> string
(** ["landmark_off_picture"], or {!Camera_aim.error_code}. *)

val error_detail : Camera_aim.landmark -> error -> string
(** What went wrong. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  template_png:string ->
  Camera_aim.tap_rate ->
  Camera_aim.landmark ->
  (unit, error) result
(** Upload [template_png] (the landmark template's bytes), match it in the
    landmark's area with its matcher's probe and tap the camera until it sits at
    its target. *)
