(** Reads one line of FRLG text by drawing each candidate in the game's font and
    scoring it with [core.template_match@1] over the line's box: the
    best-scoring candidate is the text, unless even it scores above
    {!max_score}. The probes compare masks ({!ink}), so the text's color does
    not matter. No OCR: a line can only read as one of its candidates, so a
    caller keeps them few (a bag row: the open pocket's names; a TM case row:
    the TM and HM moves). *)

type reading =
  | Read of { text : string; score : float }
  | No_match of { best : string option; score : float }
      (** the line shows none of the candidates (blank row, another screen) *)

val ink : Wire.color_range
(** Dark text: red and green 0..144, any blue. That holds the list windows'
    gray, the summary's near-black and a registered item's blue, and leaves out
    their shadows, the window backgrounds and the summary's teal. *)

val max_score : float
(** The highest [score] (fraction of differing mask pixels) a match may have:
    right reads score 0.0188 at most, a line showing none of the candidates
    0.034 at least. A word missing from the candidates can read as a near one:
    candidates must cover the line. *)

val light_ink : Wire.color_range
(** White text: every channel 200..255. The battle's messages are white on its
    teal box (41, 82, 107), with a dark shadow; measured on mGBA frames. *)

val option_value_ink : Wire.color_range
(** The OPTION menu's values, peach with a red shadow: red 100..255, green
    100..210, blue 80..140. It leaves out the shadow and the rows' grey and
    white, and holds the greys 100..140 its templates are drawn in. *)

val template :
  ?ink:Wire.color_range ->
  Glyph_table.t ->
  Text_lines.t ->
  string ->
  (string, string) result
(** The candidate's mask where the line shows it, as PNG bytes for
    [probe.upload_template]: {!Text_lines.template_height} rows, the line's
    width, the text in [ink] (default {!ink}) on black, or black on white for a
    dark ink. [Error] when the ink holds no grey to draw it in. *)

val probe_id : Text_lines.t -> string -> string
(** ["<line id>/<candidate>"]. *)

val probe :
  ?ink:Wire.color_range ->
  Text_lines.t ->
  string ->
  template:string ->
  Wire.probe_spec
(** The candidate's [core.template_match@1] probe with [ink] (default {!ink})
    over the line's box, [Latest] delivery. [template] is the upload's hash (or,
    for the offline [probe_images] tool, the PNG's path). *)

val pick :
  ?max_score:float ->
  Text_lines.t ->
  string list ->
  Effects.measurements ->
  reading
(** The best candidate among those with a result in the frame, scoring at most
    [max_score] (default {!max_score}). *)

val pick_preferring :
  ?max_score:float ->
  Text_lines.t ->
  string list ->
  fallback:string list ->
  Effects.measurements ->
  reading
(** {!pick} among the candidates, and among [fallback] only when none of them
    reads: for a candidate that matches wherever the line shows little, as a
    blank naming-screen cell (a space). *)

val template_probe :
  ?ink:Wire.color_range ->
  Glyph_table.t ->
  Text_lines.t ->
  string ->
  (string * (template:string -> Wire.probe_spec), string) result
(** Draws the candidate on [line] and pairs the PNG with its probe builder,
    without uploading yet (for {!upload_many}). *)

val upload_many :
  ('a -> (string * (template:string -> Wire.probe_spec), string) result) ->
  'a list ->
  (Wire.probe_spec list, string) result
(** Builds every item's PNG and probe builder first, stopping on the first
    [Error] before uploading any template; when all succeed, uploads each PNG
    and returns the probes in order. *)

val probes :
  ?ink:Wire.color_range ->
  Glyph_table.t ->
  Text_lines.t ->
  string list ->
  (Wire.probe_spec list, string) result
(** One probe per candidate, its template uploaded (the handler sends each
    distinct PNG once per connection); the caller subscribes them and {!pick}s.
    [Error] if a candidate cannot be drawn on the line. *)

val all_present : Wire.probe_spec list -> Effects.measurements -> bool
(** [true] when the frame carries a reading for every probe in the list. *)

val await_probes :
  ?timeout_ms:int ->
  what:string ->
  Wire.probe_spec list ->
  (Effects.measurements, string) result
(** Subscribes the probes, returns the first frame carrying them all within
    [timeout_ms] (default 1000), and unsubscribes. [Error] names [what] on
    timeout. *)

val read_preferring :
  ?max_score:float ->
  ?ink:Wire.color_range ->
  Glyph_table.t ->
  Text_lines.t ->
  string list ->
  fallback:string list ->
  (reading, string) result
(** {!read}, picked with {!pick_preferring}: one frame for both lists. *)

val read :
  ?max_score:float ->
  ?ink:Wire.color_range ->
  Glyph_table.t ->
  Text_lines.t ->
  string list ->
  (reading, string) result
(** Subscribes {!probes} and {!pick}s from the first frame that has them all,
    then unsubscribes them. [Error] if a candidate cannot be drawn on the line
    or no such frame comes within a second. *)
