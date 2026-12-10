(** Where a Mart's BUY screens print their numbers, in game pixels, in the small
    font: the money in the MONEY box at the top left and the quantity in the box
    that asks how many. Measured on Switch captures (the digits' ink against the
    small font's glyphs). New: the fork's ConsoleMartActions
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart) buys by count and time and
    reads neither. *)

val money_max_digits : int
(** 6: the money stops at 999,999. *)

val money_digit : int -> Text_lines.t
(** Digit [k] of the money, counted from the right (0: ones). The money is
    right-aligned with the yen sign just left of its first digit, so the cell
    past the first digit shows the sign, which no digit matches (0.12 at least).
    Read with {!Number_reading.small_max_score}: right digits score 0.032 at
    most on full-size captures. The run records' 640x360 frames blur the small
    font past that (0.04 to 0.08), so they do not read. *)

val quantity_digits : int
(** 2: the quantity box shows ["×NN"], leading zero kept, up to 99. *)

val quantity_digit : int -> Text_lines.t
(** Digit [k] (0: tens) of the quantity box's ["×NN"]. *)

val quantity_max_score : float
(** 0.075: the highest score a quantity digit may read with. Both cells always
    hold a digit while the box shows, so the gate only tells the box from its
    absence: the right digit scores 0.064 at most on the run records' 640x360
    frames (0.037 for most), a cell with no box 0.107 at least. *)
