(** Probe specs, the probes a client subscribes. What the probes measure is
    {!Probe_result}. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe spec. *)

type box = Probe_box.t = { x : float; y : float; w : float; h : float }
(** Where a probe looks: left, top, width and height, normalized 0..1 to the
    game picture (the [hello] backend's [viewport]), not to the frame. *)

val box_of_json : json -> (box, string) result
(** A box object [{x, y, w, h}]; a missing field is an [Error]. *)

val json_of_box : box -> json
(** A box object, as {!box_of_json} reads it. *)

(** How often a probe's results reach the client ([delivery] on the wire). *)
type delivery =
  | Every
      (** ["every"]: on every captured frame, none skipped (the daemon's
          [status] then says ["full"] fidelity) *)
  | Latest
      (** ["latest"]: on the newest frame when the client is ready; frames
          between may be skipped *)

type color_range = { min : int * int * int; max : int * int * int }
(** An inclusive (r, g, b) range, 0..255 per channel: a pixel is in it when each
    channel lies between [min]'s and [max]'s. *)

type probe_spec = {
  id : string;
  kind : string;  (** an open set, e.g. ["core.color_stats@1"] *)
  box : box;
  delivery : delivery;
  template : string option;
      (** [core.template_match@1], [core.template_ncc@1] and [core.find@1] only:
          the hash [probe.upload_template] returned on this connection. *)
  ink : color_range option;
      (** [core.template_match@1] only: compare the masks of the pixels in this
          range instead of the colors. *)
  skip_seams : bool;
      (** [core.template_match@1] with [ink] only: leave out of the comparison
          the scaled template mask's seam pixels, which straddle two game
          pixels; [false] for every other probe. *)
  color_range : color_range option;  (** [core.color_count@1] only *)
  test : Line_shares.test;  (** [core.line_shares@1] only; else [[]] *)
  find : Blob_find.params option;  (** [core.find@1] only *)
  motion_flow : Motion_flow.params option;  (** [core.motion_flow@1] only *)
  keyframe : Keyframe_match.params option;  (** [core.keyframe_match@1] only *)
  camera_place : Camera_place.params option;  (** [core.camera_place@1] only *)
  upright_quads : Upright_quads.params option;
      (** [core.upright_quads@1] only *)
  ocr : Ocr.params option;  (** [core.ocr@1] only *)
  pixel_shifts : Pixel_shifts.params option;  (** [core.pixel_shifts@1] only *)
  scale : float option;
      (** [scale] on the wire, [None] is 1.0. [core.template_ncc@1]: the
          template's size, as a multiple of its size in frame pixels.
          [core.gray_pixels@1]: the pixels' size as a share of the box's game
          pixels, above 0 and at most 1. *)
}
(** One probe a client subscribes: its [id] (which names its results), its
    [kind], its [box] and [delivery], and the settings of its kind; the other
    kinds' settings are [None] (or [[]]). *)

val color_stats_kind : string
(** ["core.color_stats@1"], the kind {!color_stats_probe} subscribes. *)

val template_match_kind : string
(** ["core.template_match@1"], the kind {!template_match_probe} subscribes. *)

val template_ncc_kind : string
(** ["core.template_ncc@1"], the kind {!template_ncc_probe} subscribes. *)

val color_count_kind : string
(** ["core.color_count@1"], the kind {!color_count_probe} subscribes. *)

val line_shares_kind : string
(** ["core.line_shares@1"], the kind {!line_shares_probe} subscribes. *)

val find_kind : string
(** ["core.find@1"], the kind {!find_probe} subscribes. *)

val gray_pixels_kind : string
(** ["core.gray_pixels@1"], the kind {!gray_pixels_probe} subscribes. *)

val motion_flow_kind : string
(** ["core.motion_flow@1"], the kind {!motion_flow_probe} subscribes. *)

val keyframe_match_kind : string
(** ["core.keyframe_match@1"], the kind {!keyframe_match_probe} subscribes. *)

val camera_place_kind : string
(** ["core.camera_place@1"], the kind {!camera_place_probe} subscribes. *)

val upright_quads_kind : string
(** ["core.upright_quads@1"], the kind {!upright_quads_probe} subscribes. *)

val ocr_kind : string
(** ["core.ocr@1"], the kind {!ocr_probe} subscribes. *)

val pixel_shifts_kind : string
(** ["core.pixel_shifts@1"], the kind {!pixel_shifts_probe} subscribes. *)

val color_stats_probe : id:string -> box:box -> delivery:delivery -> probe_spec
(** A [core.color_stats@1] probe: the mean and standard deviation of [box]'s
    colour. *)

val template_match_probe :
  ?ink:color_range ->
  ?skip_seams:bool ->
  id:string ->
  box:box ->
  delivery:delivery ->
  template:string ->
  unit ->
  probe_spec
(** A [core.template_match@1] probe: the best placement inside [box] of the
    uploaded template [template] (a hash); [ink] compares in-range masks, and
    [skip_seams] (needs [ink]) only the scaled mask's whole pixels. *)

val template_ncc_probe :
  ?scale:float ->
  id:string ->
  box:box ->
  delivery:delivery ->
  template:string ->
  unit ->
  probe_spec
(** A [core.template_ncc@1] probe: grayscale zero-mean normalized
    cross-correlation ([-1..1], higher is better) of the uploaded template whose
    hash is [template] inside [box], resized by [scale] (default 1.0) after its
    scaling to frame pixels. *)

val color_count_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  min:int * int * int ->
  max:int * int * int ->
  probe_spec
(** A [core.color_count@1] probe: the share of [box]'s pixels within [min..max],
    and their mean colour. *)

val line_shares_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  test:Line_shares.test ->
  (probe_spec, string) result
(** [Error] for an empty test, which the daemon refuses. *)

val find_probe :
  ?template:string ->
  id:string ->
  box:box ->
  delivery:delivery ->
  Blob_find.params ->
  probe_spec
(** [core.find@1] over [box] with these params; [template] asks for each blob's
    [score]. *)

val gray_pixels_probe : id:string -> box:box -> delivery:delivery -> probe_spec
(** A [core.gray_pixels@1] probe: [box]'s pixels as 8-bit grayscale, in game
    pixels. *)

val scaled_gray_pixels_probe :
  scale:float ->
  id:string ->
  box:box ->
  delivery:delivery ->
  (probe_spec, string) result
(** A [core.gray_pixels@1] probe whose pixels come back at [scale] of the box's
    game pixels; [Error] unless [scale] is above 0 and at most 1. *)

val motion_flow_probe :
  ?scale:float ->
  ?grid:Motion_flow.grid ->
  ?min_dt_ms:float ->
  ?include_cells:bool ->
  id:string ->
  box:box ->
  delivery:delivery ->
  unit ->
  (probe_spec, string) result
(** A [core.motion_flow@1] probe: grid phase-correlation optical flow over
    [box]. Returns [Error] if any parameter is outside its allowed range. *)

val keyframe_match_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  Keyframe_match.params ->
  probe_spec
(** A [core.keyframe_match@1] probe: the picture inside [box] (less the params'
    excludes) matched against each reference. *)

val camera_place_probe :
  id:string -> box:box -> delivery:delivery -> Camera_place.params -> probe_spec
(** A [core.camera_place@1] probe: the picture inside [box] (less the params'
    excludes) placed in each map. *)

val upright_quads_probe :
  id:string ->
  box:box ->
  delivery:delivery ->
  Upright_quads.params ->
  probe_spec
(** A [core.upright_quads@1] probe: pale four-sided figures near the params'
    line, inside [box]. *)

val ocr_probe :
  id:string -> box:box -> delivery:delivery -> Ocr.params -> probe_spec
(** [core.ocr@1]: the text of the one line in [box]. *)

val pixel_shifts_probe :
  id:string -> box:box -> delivery:delivery -> Pixel_shifts.params -> probe_spec
(** A [core.pixel_shifts@1] probe: how far each part of the picture moved since
    an earlier one. The daemon refuses a [box] that is not the whole picture. *)

val probe_spec_of_json : json -> (probe_spec, string) result
(** One probe of a [subscribe] request; a missing field, an unknown delivery or
    a kind's bad settings is an [Error]. *)

val json_of_probe_spec : probe_spec -> json
(** One probe of a [subscribe] request, as {!probe_spec_of_json} reads it;
    settings that are [None] (or [[]]) are left out. *)
