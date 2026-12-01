(** Reader: SV's Options list (console A, English and Traditional Chinese,
    2026-11-30, 1080p). A header (x 300 to 1000, y 15 to 65) and footer (x 0 to
    1300, y 1005 to 1065) in the game's colour, Violet's purple (about (149, 50,
    212) and (144, 45, 197)) or Scarlet's orange (about (228, 100, 6) and (225,
    97, 8)), frame 17 rows, ten on screen 80 pixels apart; the list scrolls and
    wraps. The highlighted row is a yellow bar with dark text (about (40, 43,
    37)), the others white text, so a dark-ink template ({!row_template},
    {!value_template}) matches only the highlighted row: its name searched in x
    80 to 620, its value in x 660 to 1000 (between the arrows), y 140 to 940,
    with ink every channel 0 to 100. On console A's English frames a template
    scores 0.003 at most on its own row or value and 0.088 at least on any
    other; on its Traditional Chinese frames a row scores 0.010 at most on its
    own row and 0.078 at least on any other (camera up/down against left/right,
    which share 鏡頭). The templates are cut from the game's text in its language,
    one set per language tag: another language's names and values do not match
    them. *)

val row_template : language:string -> string -> string
(** A row's name template from the repo root, in the game's language (its tag,
    as ["en"]), ["src/games/pokemon/sv/assets/options/<tag>/row-<name>.png"] (as
    ["text-speed"]), cut from the highlighted row. English ([en]) and
    Traditional Chinese ([zh-Hant]) are cut (console A, 2026-11-30). *)

val value_template : language:string -> string -> string
(** A value's template,
    ["src/games/pokemon/sv/assets/options/<tag>/value-<v>.png"] (as ["fast"],
    ["dont-show"]). *)

val screen_probes : picture:Wire.box -> Wire.probe_spec list
(** The header's and footer's colours. *)

val target_probes :
  picture:Wire.box ->
  row:Effects.template_hash ->
  value:Effects.template_hash option ->
  Wire.probe_spec list
(** The searches for one row's name and, when given, the value wanted on it. *)

val shown : Effects.measurements -> bool
(** The Options list: header and footer each purple (red 110 to 190, green 90 at
    most, blue 160 up) or orange (red 190 up, green 60 to 140, blue 50 at most),
    their stddevs summing to 60 at most. *)

val max_score : float
(** The highest template score at which a row's name or value counts as found on
    the highlighted row: 0.04. *)

val on_row : Effects.measurements -> bool
(** On the list, the searched row's name highlighted (scoring {!max_score} or
    less). *)

val value_set : Effects.measurements -> bool
(** On the list, the searched value matched within 20 pixels of the row's name's
    height: the highlighted row holds it. *)
