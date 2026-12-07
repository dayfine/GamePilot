(** Reads the box screen's title (a box's name) back: each candidate drawn where
    the game centres it ([InitBoxTitle]) and matched by its dark outline
    ({!ink}). New, not in the fork. The outline, not the white text, is matched:
    some wallpapers have whites of their own behind the name. Read with the hand
    on the title or on the first slot (elsewhere on the top row it covers the
    name). Near names score close (BOX6 against BOX8), so a caller passes every
    name the box may show. *)

val margin : int
(** 10. *)

val ink : Wire.color_range
(** Every channel 0..98: the outline, not the title bars' darkest pictures (99
    on Seafloor and City). *)

val max_score : float
(** 0.006: about half a one-letter-off name's score on mGBA (0.011), much
    tighter than {!Line_reading.max_score}; right names score 0.0032 at most. *)

val pick :
  Glyph_table.t -> string list -> Effects.measurements -> Line_reading.reading
(** The best candidate, each scored on its own line, within {!max_score}. *)

val read : Glyph_table.t -> string list -> (Line_reading.reading, string) result
(** Uploads each candidate's template, picks from the first frame with all their
    probes; [Error] when a candidate cannot be drawn or no such frame comes
    within a second. *)

val probes :
  Glyph_table.t -> string list -> (Wire.probe_spec list, string) result
(** Each candidate's probe, its template uploaded. *)

val template : Glyph_table.t -> string -> (Text_lines.t * string, string) result
(** The candidate's line and PNG template (its outline): for the offline probe
    specs. *)

val probe_of : Text_lines.t -> string -> template:string -> Wire.probe_spec
(** The candidate's probe over its line's glyph rows 0-11 with 2 pixels' slack,
    on the template's whole pixels; [template] is the upload's hash or, offline,
    the PNG's path. *)
