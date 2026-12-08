(** Reads a word field of the Easy Chat mail editor, for the Mail Glitch's proof
    that the glitched record is read back (docs/mail-glitch-use.md, proof A).
    Not in the fork. Each candidate is matched on its own width plus the {!gap},
    so neither the next field nor a longer word that starts the same way
    matches. *)

val blank : string
(** An empty field: ["_______"] (pokefirered [CHAR_UNDERSCORE], an extra symbol,
    given ['_'] in the glyph table). *)

val unknown_word : string
(** ["???"]. *)

val gap : int
(** The blank pixels after a word: 17. *)

val line : Glyph_table.t -> string -> (Text_lines.t, string) result
(** Field 1's line for this candidate: its width plus {!gap}. [Error] for a
    character the font lacks. *)

val pick :
  Glyph_table.t -> string list -> Effects.measurements -> Line_reading.reading
(** The best of the candidates, each scored on its own {!line}. *)

val read : Glyph_table.t -> string list -> (Line_reading.reading, string) result
(** Uploads each candidate's template, subscribes them, picks from the first
    frame with them all, and unsubscribes. [Error] for a character the font
    lacks or no such frame within a second. *)

val await_read :
  Glyph_table.t ->
  string list ->
  timeout_ms:int ->
  (Line_reading.reading, string) result
(** As {!read}, but from the first frame on which a candidate reads, for an
    editor still opening; after [timeout_ms], the last frame's reading (or
    [No_match] when no frame had the probes). [Error] if a candidate fails. *)

(** {1 Any field} *)

val first_left : int
(** A row's first field starts at x 41 ({!Text_lines.mail_field_one}). *)

val next_left : Glyph_table.t -> left:int -> string -> (int, string) result
(** Where the field after one showing this text starts: after its width and the
    {!gap}. [Error] names a character the font lacks. *)

val read_field :
  Glyph_table.t ->
  row:int ->
  left:int ->
  string list ->
  (Line_reading.reading, string) result
(** The field on [row] (0..4) starting at [left] read as the best of the
    candidates, each scored on its own width plus the {!gap}
    ({!Text_lines.mail_field}), from the first frame with all their probes;
    [Error] for a character the font lacks or no such frame within a second. *)
