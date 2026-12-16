(** Scene-organized reader test fixtures and completeness checks.

    Frames live under [scenes/<theme>/<frame>.<ext>] and are probed into
    [fixtures/scenes.probes.jsonl]. Helpers here partition those entries by
    theme, check within-theme expectations with no silent gaps or dead entries,
    and check cross-theme negatives with optional allowlists. *)

type scene_frame = {
  theme : string;  (** Theme directory name, e.g. ["meadow"]. *)
  name : string;  (** File name without extension, e.g. ["alert-left"]. *)
  path : string;  (** Original fixture path, e.g. ["meadow/alert-left.jpg"]. *)
  probes : (string * Wire.probe_result) list;  (** Probe results by id. *)
}
(** One probed frame parsed from [fixtures/scenes.probes.jsonl]. *)

type partition = {
  in_theme : scene_frame list;  (** Frames belonging to the requested theme. *)
  other_themes : scene_frame list;  (** Frames belonging to every other theme. *)
}
(** Frames split into one theme and all other themes. *)

type allow_entry = {
  theme : string;  (** Other theme containing the intentionally shared frame. *)
  name : string;  (** Frame name without extension. *)
  reason : string;  (** Why the reader is expected to match on this frame. *)
}
(** A cross-theme frame where a reader match is intentionally allowed. *)

(** A failure reported by {!check_theme}. *)
type theme_error =
  | Empty_theme of string
      (** No frames in the fixture belong to the requested theme. *)
  | Missing_expectation of scene_frame
      (** A frame in the theme has no declared expectation. *)
  | Unknown_expectation of string
      (** A declared expectation names no frame in the theme. *)
  | Duplicate_expectation of string
      (** A frame name appears more than once in the declared expectations. *)
  | Check_failed of {
      frame : scene_frame;  (** The frame whose check failed. *)
      detail : string;  (** Failure message returned by the check callback. *)
    }  (** The reader check returned [Error detail] on this frame. *)

(** A failure reported by {!check_cross_theme}. *)
type cross_theme_error =
  | Unexpected_match of {
      frame : scene_frame;  (** The frame outside the reader's theme. *)
      reading : string;  (** Non-empty reading produced by the reader. *)
    }  (** The reader matched on a frame outside its theme without allowlist. *)
  | Stale_allowlist of allow_entry
      (** An allowlist entry names a frame that is missing or did not match. *)
  | Blank_allowlist_reason of allow_entry
      (** An allowlist entry has an empty or whitespace-only reason. *)

val parse_scene_frame : Wire.image_probes -> (scene_frame, string) result
(** Splits an image-probe entry's [<theme>/<file>.<ext>] path into a
    {!scene_frame}. Returns [Error] if the path is not [<theme>/<file>]. *)

val load_scenes : string -> (scene_frame list, string) result
(** Reads a [scenes.probes.jsonl] file and parses every entry into a
    {!scene_frame}. *)

val theme_frames : theme:string -> scene_frame list -> partition
(** Partitions [scene_frame]s into those in [theme] and those in all other
    themes, preserving order. *)

val check_theme :
  theme:string ->
  frames:scene_frame list ->
  expected:(string * 'a) list ->
  check:(scene_frame -> 'a -> (unit, string) result) ->
  (unit, theme_error list) result
(** Checks every frame in [theme]: fails if the theme has no frames, if any
    frame lacks an expectation, if any expectation is duplicated or names no
    frame in [theme], or if [check] returns [Error] on any frame. *)

val check_cross_theme :
  theme:string ->
  frames:scene_frame list ->
  ?allowlist:allow_entry list ->
  read:(scene_frame -> string option) ->
  unit ->
  (unit, cross_theme_error list) result
(** Checks every frame outside [theme]: fails if [read] returns [Some reading]
    for a non-allowlisted frame, or if an allowlist entry has a blank reason or
    is stale: it names no frame outside [theme] that [read] returns
    [Some reading] for. *)

val format_theme_error : theme_error -> string
(** Formats one {!theme_error} for test failure output. *)

val format_cross_theme_error : cross_theme_error -> string
(** Formats one {!cross_theme_error} for test failure output. *)
