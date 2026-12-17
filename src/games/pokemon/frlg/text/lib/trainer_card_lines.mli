(** Where the Trainer Card's front prints the trainer ID, in game pixels:
    "IDNo." then 5 digits with leading zeros in the top right (pokefirered
    trainer_card.c, [PrintIdOnCard]), on the English card. The money and the
    Pokédex count are {!Text_lines.trainer_card_money_digit} and
    {!Text_lines.trainer_card_dex_digit}. New: the fork reads the ID by
    waterfilled digits (PokemonFRLG_TrainerIdReader.cpp). *)

val tid_digits : int
(** 5. *)

val tid_digit : int -> Text_lines.t
(** Digit [k] of the trainer ID, counted from the right (0: ones). *)

val tid_max_score : float
(** 0.04: the highest score a digit may read with. On the Switch the ID's pale
    box scores right digits up to 0.0285, above {!Line_reading.max_score}, and
    wrong ones 0.061 at least; mGBA's read 0. *)
