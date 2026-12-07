(** Simplified Chinese's name keyboard switched to its English (letters) mode
    before the name is typed, ported from the fork's
    PokemonLZA_AutoStoryNewGame.cpp. The keyboard opens in Pinyin (拼音); its
    English key (英文, the fourth key of the bottom row) gives the Latin first
    page every other language types on ({!Switch.Keyboard_typing}).

    Where it differs: the cursor reader does not read the bottom row, so the
    last steps are taken from the last key read and checked by reading the key
    above the English key after the A. *)

val english_key_column : int
(** 3: the English key's column, under "4", "r", "f" and "v". *)

val switch : Switch.Keyboard_typing.game_steps -> (unit, string) result
(** Moves to the English key and presses A, then back up onto "v"; [Error] when
    the cursor never reads in 16 reads, or does not read on "v" after. *)
