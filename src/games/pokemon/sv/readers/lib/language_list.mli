(** Reader: SV's language list, a new game's first screen. Nine rows down the
    middle of the frame, 80 pixels apart, the first (y 236 to 314) the console's
    own language and the others in a fixed order (console A, set to Traditional
    Chinese, 2026-11-30: 繁體中文, English, Español (España), Français, Deutsch,
    Italiano, 日本語, 한국어, 简体中文). The highlighted row is a yellow bar (x 634 to
    1264) with dark text, the others white text on dark blue.

    A row is told by a strip of the bar right of every label (x 1160 to 1240, y
    24 to 59 into the row), and a language by its white label
    ({!label_template}): a [core.template_match@1] search of the list (x 640 to
    1280, y 230 to 960) with white as ink. A label matches only on its own row
    and only while it is not highlighted (0.000 there on console A's frames,
    0.17 at least on another row or highlighted), so the language under the
    highlight is never matched: the caller moves off it to read it. *)

val rows : int
(** The list's row count (9), for a highlight moving off the last row. *)

val label_template : string -> string
(** A language tag's label template, from the repo root:
    ["src/games/pokemon/sv/assets/new-game/language-<tag>.png"], cut from
    console A's list of 2026-11-30 at 1080p. *)

val probes :
  picture:Wire.box -> label:Effects.template_hash -> Wire.probe_spec list
(** The rows' strips and the label's search, with its template uploaded. *)

val highlighted_row : Effects.measurements -> int option
(** On the language list, the highlighted row (0 to 8): one strip yellow and the
    others dark blue; [None] on any other screen. *)

val max_label_score : float
(** The highest template score at which a language's label counts as found on a
    row (0.08). *)

val label_row : Effects.measurements -> int option
(** The row (0 to 8) whose white label is the searched language's, when it
    scores {!max_label_score} or less; [None] when it is highlighted or not on
    screen. *)
