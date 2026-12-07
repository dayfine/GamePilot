(** Reader: Pokémon HOME's box number, the counter under HOME's box ("152/300",
    dark grey on white, 17 px a character, y 785 to 808). Its "/300" is found by
    a [core.template_match@1] probe with ink (the pixels each channel 170 or
    under) along (150, 780, 150, 34); a score of 0.1 or less means the box
    screen shows (0.020 at most on the boxes, shifted too; 0.273 at least
    elsewhere). The text is neither left- nor right-aligned: each digit fewer
    moves the slash 4 px left and the digits 13 px right, so the slash's place
    gives the number's length (x 204 for 3 digits, 200 for 2, 196 for 1).

    Each length has its own digit windows and, for 1 and 2 digits, a guard
    window on the cell left of the first digit. Each window is read by one probe
    per digit template, the lowest score winning: a digit at 0.08 or less (the
    right digit 0.038 at most, the next best 0.102 at least), blank paper at
    0.15 or more, unread in between. The number reads when the slash's length's
    guard is blank and each of its digit windows reads a digit, and not
    otherwise: a 3-digit box read with a shorter number's slash reads nothing
    (its first digit fills the guard, or a window holds no digit), never a wrong
    box (which would move the wrong Pokémon). There is no OCR: every digit needs
    a template, and the steps refuse to move anything until all ten are there
    ({!complete}). *)

type templates = {
  slash : Effects.template_hash;  (** "/300" *)
  digits : (int * Effects.template_hash) list;  (** the digits with one *)
}
(** The counter's uploaded templates. *)

val complete : templates -> bool
(** All ten digits have a template. *)

val probes : templates -> Wire.probe_spec list
(** The slash's probe and one per digit template in every length's windows. *)

val shown : Effects.measurements -> bool
(** The counter's "/300" shows: the box screen. *)

val number : Effects.measurements -> int option
(** HOME's box number; [None] when the slash does not show or shows at no
    length's place, or that length's guard is not blank, or one of its digit
    windows reads no digit. *)

val counter_to_string : Effects.measurements -> string
(** The slash's score and place, and each length's windows' best digit and
    score, for a log line. *)
