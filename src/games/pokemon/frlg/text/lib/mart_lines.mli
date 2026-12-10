(** Where a Mart's BUY screens print their numbers, in game pixels, in the small
    font: the money in the MONEY box at the top left and the quantity in the box
    that asks how many. New: the fork's ConsoleMartActions
    (Programs/AutoStory/PokemonFRLG_AutoStoryMart) buys by count and time and
    reads neither. *)

val money_max_digits : int
(** 6: the money stops at 999,999. *)

val money_digit : int -> Text_lines.t
(** Digit [k] of the money, counted from the right (0: ones), read with
    {!Number_reading.small_max_score}: on a full-size capture only, as a 640x360
    record blurs the small font past it. *)

val quantity_digits : int
(** 2: the quantity box shows ["×NN"], leading zero kept, up to 99. *)

val quantity_digit : int -> Text_lines.t
(** Digit [k] (0: tens) of the quantity box's ["×NN"]. *)

val quantity_max_score : float
(** 0.075: the highest score a quantity digit may read with. Both cells hold a
    digit while the box shows, so it only tells the box from its absence, loose
    enough for a 640x360 record too. *)
