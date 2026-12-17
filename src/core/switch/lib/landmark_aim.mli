(** {!Camera_aim} on the Switch: the landmark's template uploaded and matched on
    fresh frames while the right stick taps the camera toward it. Game-agnostic:
    the game gives the template's bytes and its {!Camera_aim.tap_rate}. *)

(** Why the camera is not aimed. *)
type error =
  | Off_picture  (** The landmark's area is not inside the game picture. *)
  | Not_png  (** The template's bytes do not start as a PNG's. *)
  | Not_template
      (** The landmark is read by the game's colour reader
          ({!Camera_aim.Colour_reader}): the game gives its {!watch}. *)
  | Aim of Camera_aim.error  (** Not seen, or not aimed in time. *)

val error_code : error -> string
(** ["landmark_off_picture"], ["landmark_template_not_png"],
    ["landmark_not_template"], or {!Camera_aim.error_code}. *)

val error_detail : Camera_aim.landmark -> error -> string
(** What went wrong. *)

type watch = {
  probes : Wire.probe_spec list;  (** The landmark's probes, one per scale. *)
  read : Effects.measurements -> Camera_aim.sighting list;
      (** The template's best placement at each scale on a frame. *)
}
(** A landmark watched on the frames of a race the caller runs. *)

val watch :
  picture:Wire.box ->
  template_png:string ->
  Camera_aim.landmark ->
  (watch, error) result
(** Upload [template_png] and give the probes to hold and how to read them. *)

val align_watch :
  log:(string -> unit) ->
  Camera_aim.tap_rate ->
  Camera_aim.landmark ->
  watch ->
  (unit, error) result
(** Hold the watch's probes and tap the camera until its best sighting sits at
    the landmark's target: how a game aims at a landmark its own colour reader
    reads. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  template_png:string ->
  Camera_aim.tap_rate ->
  Camera_aim.landmark ->
  (unit, error) result
(** Upload [template_png] (the landmark template's bytes, in game pixels of a
    1920-wide picture), match it in the landmark's area with its matcher's
    probe, one probe per scale ([core.template_ncc@1]'s [scale]), and tap the
    camera until the best placement sits at its target. *)
