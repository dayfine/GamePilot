(** 01.01's first step: the new game's "Confirm Choices" screen, then "Ready!":
    ported from PokemonLZA_AutoStoryNewGame.cpp. [not_on_confirm_choices] (which
    repeats: nothing was pressed) when the screen does not read within 2 s;
    [confirm_not_ready] when the highlight never reads on "Ready!".

    Where it differs: the name and language on the screen are not read (the fork
    checks the profile by OCR); they are the user's, made by hand. *)

val run : Steps.game_steps -> Steps.outcome
(** "Ready!" confirmed, as above. *)
