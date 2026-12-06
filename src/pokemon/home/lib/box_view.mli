(** Reader: Pokémon HOME's box screen, a game connected: HOME's box on the left,
    the game's on the right, each six columns by five rows. Measured on console
    B's captures of 2026-11-24 (the BDSP banking run, [test/images]).

    - The box number: the counter under HOME's box ("152/300", dark grey on
      white, about 17 px a character, y 785 to 808). Its "/300" is found by a
      [core.template_match@1] probe with ink (the pixels each channel 170 or
      under) along (150, 780, 150, 34); a score of 0.1 or less means the box
      screen shows (0.020 at most on the boxes, shifted too; 0.273 at least
      elsewhere). The digits are right-aligned against the slash: three windows
      26 px wide at x 149, 166 and 183 (17 px apart) hold a 3-digit number's
      digits, a 2-digit number's in the last two (box 46: "4" in the middle
      window, "6" in the last, the slash at x 200 against 204 for 152..167,
      which the windows' 4 px slack absorbs). Each window is read by one probe
      per digit template, the lowest score winning. A window reads a digit at
      0.08 or less (the right digit 0.038 at most, the next best 0.102 at least,
      an 8 against a 3; boxes 152, 158, 159, 164, 167 and 46, shifted too),
      blank paper at 0.15 or more (box 46's first window: 0.182 under every
      shift), and is unread in between. The number is the digits after the
      leading blank windows: a blank after a digit, an unread window or no digit
      at all reads no number, so a 3-digit box whose first digit reads poorly is
      never taken for a 2-digit one (a wrong box would move the wrong Pokémon).
      A 1-digit box should follow the same rule (its digit in the last window),
      but none has been captured: its middle window, which may catch the digit's
      left edge, is unverified. Measured on console B's captures of
      2026-11-24/25 (3 digits) and console A's of 2026-12-05 (box 46). The
      digits are cut from those captures: the ink's columns (170 or under) and 2
      px each side, y 783 to 810. There is no OCR: every digit needs a template,
      and the steps refuse to move anything until all ten are there
      ({!complete}).
    - A slot: 56 px round (1920 × (0.073 + 0.0725 col), 1080 × (0.228 + 0.112
      row)) on the left, from 1920 × 0.5635 on the right. Empty is flat and
      light: its stddevs summing to 25 or less and its mean to 550 or more.
      Empty slots read 20 at most, shifted too; the palest Pokémon, Mew, 42
      (29.5 brightened by 1.1, its whites clipped).
    - The cursor: the green arrow (green over 150 and over red and blue by 60)
      over a slot, which bobs: (cx - 25, cy - 112, 50, 54), 0.15 of it green.
      The tooltip's green underline over a neighbour reads 0.08 at most. *)

(** The two boxes on the screen. *)
type pane =
  | Home_box  (** HOME's box, on the left *)
  | Game_box  (** the game's box, on the right *)

type slot = { pane : pane; row : int; col : int }
(** A slot of a box, row and column 0-based from the top left. *)

val columns : int
(** 6. *)

val slot_rows : int
(** 5. *)

type templates = {
  slash : Effects.template_hash;  (** "/300" *)
  digits : (int * Effects.template_hash) list;  (** the digits with one *)
}
(** The box counter's uploaded templates. *)

val complete : templates -> bool
(** All ten digits have a template. *)

val probes : templates -> Wire.probe_spec list
(** The counter's and every slot's probes (the cursor's are {!cursor_probes}).
*)

val cursor_probes : slot -> Wire.probe_spec list
(** The arrow's probe over the slot. *)

val shown : Effects.measurements -> bool
(** The counter's "/300" shows: the box screen. *)

val number : Effects.measurements -> int option
(** HOME's box number; [None] when the slash does not show, a window is unread,
    a blank window follows a digit, or no window reads a digit. *)

val counter_to_string : Effects.measurements -> string
(** Each digit window's best digit and score, for a log line. *)

val empty : Effects.measurements -> slot -> bool
(** The slot reads empty. *)

val occupied : Effects.measurements -> slot -> bool
(** Neither empty nor unread. *)

val pane_empty : Effects.measurements -> pane -> bool
(** Every slot of the pane reads empty. *)

val pane_occupied : Effects.measurements -> pane -> bool
(** At least one slot of the pane reads occupied. *)

val multi_select : Effects.measurements -> bool
(** The green multi-select mode icon at the top centre is active. *)

val cursor_at : Effects.measurements -> slot -> bool
(** The cursor's arrow shows over the slot. *)

(** The scan orders over HOME's box: column by column, top to bottom in each. *)
type order =
  | Right_to_left  (** the rightmost column first *)
  | Left_to_right  (** the leftmost column first *)

val first_empty : Effects.measurements -> order -> slot option
(** The first empty slot of HOME's box in that order. *)

val slot_to_string : slot -> string
(** "HOME's box row 4 column 4", "the game's box row 1 column 1". *)

val place_to_string : slot -> string
(** "row 4 column 4". *)
