(** Reader: Pokémon HOME's box number, the counter under HOME's box ("152/300",
    dark grey on white, 17 px a character, y 785 to 808). Its "/300" is found by
    a [core.template_match@1] probe with ink (the pixels each channel 170 or
    under) along (150, 780, 150, 34); a score of 0.1 or less means the box
    screen shows (0.020 at most on the boxes, shifted too; 0.273 at least
    elsewhere). The text is neither left- nor right-aligned: each digit fewer
    moves the slash 4 px left and the digits 13 px right. The slash's place
    gives the number's length: x 204 for 3 digits (boxes 152..167), 200 for 2
    (box 46), 196 for 1 (box 6), within 1.5 px (every capture and shift lands on
    the pixel). The digits' 15 px cells start at x 155, 172, 189 for 3 digits,
    168, 185 for 2 and 181 for 1. Each length has its own windows, from 6 px
    left of a cell, 26 px wide, and, for 1 and 2 digits, a guard window on the
    cell left of the first digit. Each window is read by one probe per digit
    template, the lowest score winning: a digit at 0.08 or less (the right digit
    0.038 at most, the next best 0.102 at least, an 8 against a 3; boxes 6, 46,
    152, 158, 159, 164 and 167, shifted too), blank paper at 0.15 or more (0.182
    in box 6's and 46's guards under every shift), unread in between. The number
    reads when the slash's length's guard is blank and each of its digit windows
    reads a digit, and not otherwise: a 3-digit box read with a shorter number's
    slash reads nothing (as 2 digits its first digit fills the guard, 0.009 at
    most; as 1 digit the window reads no digit, 0.212 at least), never a wrong
    box (which would move the wrong Pokémon). Box 6 and 46 are console A's
    captures of 2026-12-05; the other digits were checked only on frames made
    from them (every digit alone, 10 to 20 and a few others pasted from the
    templates: each read right, the guards 0.182). The digits are cut from
    console B's captures of 2026-11-24/25: the ink's columns (170 or under) and
    2 px each side, y 783 to 810. There is no OCR: every digit needs a template,
    and the steps refuse to move anything until all ten are there ({!complete}).
*)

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
