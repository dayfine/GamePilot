(** Reader: Pokémon HOME's box screen, a game connected: HOME's box on the left,
    the game's on the right, each six columns by five rows. Measured on console
    B's captures of 2026-11-24 (the BDSP banking run, [test/images]).

    - The box number: the counter under HOME's box, read by {!Box_counter}.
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

type templates = Box_counter.templates = {
  slash : Effects.template_hash;  (** "/300" *)
  digits : (int * Effects.template_hash) list;  (** the digits with one *)
}
(** The box counter's uploaded templates. *)

val complete : templates -> bool
(** {!Box_counter.complete}. *)

val probes : templates -> Wire.probe_spec list
(** The counter's ({!Box_counter.probes}) and every slot's probes (the cursor's
    are {!cursor_probes}). *)

val cursor_probes : slot -> Wire.probe_spec list
(** The arrow's probe over the slot. *)

val all_slots : pane -> slot list
(** The pane's 30 slots, row by row from the top left. *)

val shown : Effects.measurements -> bool
(** {!Box_counter.shown}. *)

val number : Effects.measurements -> int option
(** {!Box_counter.number}. *)

val counter_to_string : Effects.measurements -> string
(** {!Box_counter.counter_to_string}. *)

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

val cursor_slot : Effects.measurements -> pane -> slot option
(** The first slot of the pane, row by row, that the cursor's arrow shows over
    (its probes subscribed, {!cursor_probes}). The arrow's box over a row
    overlaps the bottom of the row above, so a strongly green Pokémon can read
    as the arrow one row below it; the first slot is the arrow's true place
    whenever it is above that Pokémon. *)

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
