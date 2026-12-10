(** Reads the lines of the overworld's white message box (an NPC's or a sign's
    words, the "Kosmos used the / SUPER REPEL." of an item), each as one of the
    caller's candidate lines, for a check that a talk said what the story's
    state makes the game say. Not in the fork. The box is pokefirered's standard
    text window (new_menu_helpers.c, [sStandardTextBox_WindowTemplates]: tile
    (2, 15), 26 tiles wide); the lines' places were measured on mGBA frames and
    Switch captures.

    Each candidate is matched on its own width plus the {!gap}, as
    {!Mail_fields} does: on the box's full width a short candidate would match a
    blank line, and a line still printing would match its whole text. Read in
    {!Line_reading.ink}, which holds the dark grey of most text and a man's blue
    but not a woman's red (not read yet). *)

val lines : int
(** Lines the box shows at once: 2. *)

val gap : int
(** The blank pixels after a candidate's text that must be blank on the line
    too: 8, more than a glyph, so a line still printing or longer does not match
    its start. *)

val max_score : float
(** The highest score a line may read with: 0.06. On the fixtures' frames a line
    read right scores 0.054 at most (a Switch capture, 640x360 JPEG, its colours
    brightened; mGBA frames 0.008), and a candidate the line does not show 0.067
    at least (an mGBA "zone." on a line showing "rose!"). A line still printing
    its last few letters reads as its whole text. *)

val line : Glyph_table.t -> int -> string -> (Text_lines.t, string) result
(** Line [i] (0..1) of the box for this candidate: from x 16, the glyphs' top at
    y 121 and 136, its text's width plus {!gap}. [Error] for a character the
    font lacks. *)

val pick :
  Glyph_table.t ->
  int ->
  string list ->
  Effects.measurements ->
  Line_reading.reading
(** Line [i] read as the best of the candidates, each scored on its own {!line},
    scoring at most {!max_score}. *)

val probes :
  Glyph_table.t -> string list -> (Wire.probe_spec list, string) result
(** Every candidate's probe on both lines, its template uploaded. [Error] for a
    character the font lacks. *)

val page :
  Glyph_table.t ->
  string list ->
  Effects.measurements ->
  Line_reading.reading list
(** Both lines, top first, {!pick}ed from one frame. *)

val read :
  Glyph_table.t -> string list -> (Line_reading.reading list, string) result
(** Subscribes {!probes}, reads the {!page} on the first frame that has them
    all, then unsubscribes. [Error] for a character the font lacks or no such
    frame within a second. *)
