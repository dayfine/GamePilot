(** Switch Simplified Chinese (英文) and Korean (영문) name keyboards to Latin mode,
    ported from PokemonLZA_AutoStoryNewGame.cpp. Both put their English key at
    column 3 under "v"; because the cursor reader does not read the bottom row,
    the final steps are checked by reading "v" after pressing A. *)

val english_key_column : int
(** 3: the English key's column, under "4", "r", "f" and "v". *)

val switch : Switch.Keyboard_typing.game_steps -> (unit, string) result
(** Moves to the English key and presses A, then back up onto "v"; [Error] when
    the cursor never reads in 16 reads, or does not read on "v" after. *)
