(** The level in the summary's top left ("Lv33"), shown on every page. Ported
    from the fork's level reader in Inference/PokemonFRLG_StatsReader.cpp
    ([frlg/lean]), which reads the same box on page 1 with its digit templates
    after turning the white text black; here each digit cell
    ({!Text_lines.summary_level_digit}) is matched against the font's digits in
    {!ink}. Like the fork, a level outside 2..100 does not read. English and the
    other Latin languages but Spanish (the fork's [m_box_level]); not Japanese
    or Spanish, whose boxes differ. *)

val ink : Wire.color_range
(** The level's white: red and blue 200..255, green 212..255. It leaves out the
    header's lilac by its green (205 at most) and its teal by its red, where
    {!Line_reading.light_ink} takes in a bright lilac. *)

val max_score : float
(** The highest score a digit may read with: 0.125. Right digits score 0.099 at
    most, an empty cell 0.158 at least. *)

val max_digits : int
(** 3 (Lv 100). *)

val min_level : int
(** 2: the fork's lowest level read. *)

val max_level : int
(** 100. *)

val of_digits : int option -> int option
(** A number read from the cells, kept when it is a level ({!min_level} ..
    {!max_level}). *)

val read : Glyph_table.t -> int option
(** The level on the open summary page; [None] when its first cell shows no
    digit or the number is not a level. *)
