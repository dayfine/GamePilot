(** The params and blobs of [core.find@1] (protocol v1.13): the fixed pipeline
    (colour filter, 4-connected blobs as waterfill finds them, size filter,
    scores), as CommonTools/Images/WaterfillUtilities.cpp's
    match_template_by_waterfill and CommonTools/ImageMatch's
    WaterfillTemplateMatcher with ExactImageMatcher run it
    (https://github.com/PokemonAutomation/Arduino-Source). Sizes are game
    pixels; the daemon judges nothing. *)

type json = Yojson.Safe.t
(** A decoded JSON value: a probe object's fields or a result object. *)

type filter = { low : int * int * int; high : int * int * int }
(** One colour range, (r, g, b) 0..255 each, both ends included: a mask of its
    own, as each of the fork's FILTERS. *)

type params = {
  filters : filter list;  (** non-empty, searched in order *)
  min_area : float;  (** a blob's pixels, at least 1 *)
  max_area : float option;  (** a blob's pixels, at most *)
  min_size : (float * float) option;  (** width, height; both ends included *)
  max_size : (float * float) option;
  margin : float option;  (** asks for each blob's [stray] *)
  shape : string option;
      (** an uploaded PNG's hash; asks for each blob's [overlap]. A template
          asking for [score] is the probe's own [template]. *)
  masked : bool;
      (** (v1.15) score each blob's box with the pixels outside the filter's
          range black, as the fork's [filter_by_mask] before
          MoveEffectivenessSymbol's match; [false] scores the box as it is *)
  hsv : bool;
      (** (v1.30) every range is the pixel's (h, s, v), h 0..179, not its (r, g,
          b). GamePilot's own. *)
  ground : (filter list * float) option;
      (** (v1.30) ground-coloured ranges and a margin in game pixels; asks for
          each blob's [ground]. GamePilot's own. *)
  ground_under : float option;
      (** (v1.36) with a [ground]: each blob's [ground] is told of the rows
          right under its box, not of the ring: as many as the margin or this
          share of the box's height, whichever is more. GamePilot's own. *)
  open_size : (float * float) option;
      (** (v1.36) width, height: each filter's mask first keeps only what a
          rectangle of this size fits in, so blobs a thin line joins come apart.
          [open] on the wire. GamePilot's own. *)
}
(** What a [core.find@1] probe asks the daemon for: the filters, the size
    bounds, and which scores to give each blob. *)

type blob = {
  filter : int;  (** the index of the filter that made it *)
  x : float;  (** its bounding box, game pixels of the picture *)
  y : float;
  w : float;
  h : float;
  fill : float;  (** its pixels over its box's (the fork's area_ratio) *)
  stray : float option;
      (** with a margin: the filter's other pixels within it, over its pixels *)
  score : float option;
      (** with a template: ExactImageMatcher::rmsd of its box, lower is better
      *)
  overlap : float option;
      (** with a shape: its pixels and the shape's, both over either *)
  ground : float option;
      (** with a ground: the share of the ring around its box that is ground;
          with a [ground_under], the share of its box's columns with ground
          right under it *)
}
(** One blob the daemon found, in game pixels of the picture, with the scores
    the params asked for. *)

val params :
  ?max_area:float ->
  ?min_size:float * float ->
  ?max_size:float * float ->
  ?margin:float ->
  ?shape:string ->
  ?masked:bool ->
  ?hsv:bool ->
  ?ground:filter list * float ->
  ?ground_under:float ->
  ?open_size:float * float ->
  filters:filter list ->
  min_area:float ->
  unit ->
  (params, string) result
(** The params, or why the daemon would refuse them: no filter, a range whose
    low end is above its high end or outside 0..255, [min_area] below 1 or above
    [max_area], a negative size or margin, a ground with no filter or a margin
    below 1, a [ground_under] that is negative or without a ground. *)

val filter_ok : filter -> bool
(** Each channel in 0..255 and its low end at most its high end. *)

val filter_of_json : string -> json -> (filter, string) result
(** One [{min, max}] range; [what] names it in an [Error]. *)

val json_of_filter : filter -> json
(** The range as {!filter_of_json} reads it. *)

val pair_of_json : string -> json -> (float * float, string) result
(** A list of two numbers; [what] names it in an [Error]. *)

val json_of_pair : float * float -> json
(** The two numbers as {!pair_of_json} reads them. *)

val space_of_json : string -> json -> (bool, string) result
(** A probe's [space]: whether its ranges are h, s, v. *)

val params_of_json : string -> json -> (params, string) result
(** From the probe object; [what] names it in an [Error]. *)

val params_fields : params -> (string * json) list
(** The probe object's fields for these params. *)

val of_json : string -> json -> (blob list, string) result
(** A result object's [blobs]; [what] names it in an [Error]. *)

val to_json : blob list -> json
(** The result object, [kind] included. *)
