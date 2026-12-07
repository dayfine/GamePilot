(** The game's main menu (X) opened from the overworld and closed again, as
    Mable's reward does ({!Mable_reward}) and as the [mystery_gift] story flag
    reads its Link Play row: ported from PokemonLZA_MenuNavigation.cpp (the way
    to the menu) and PokemonLZA_AutoStoryScenes.cpp (B out of it), through
    PokemonLZA_AutoStoryConsoleActions.cpp.

    Where it differs: the overworld is the party bar as the story reads it
    ({!Plza_readers.Party_bar}), not only its D-pad markers; the fork's B out of
    the box system is not ported, as nothing here reads it. *)

val enter : Steps.game_steps -> log:(string -> unit) -> Steps.outcome
(** The main menu open, as above; [log] gets ["overworld: X"] at each X and
    ["main menu"] once it shows. *)

val leave : Steps.game_steps -> Steps.outcome
(** B out of the menu until the party bar or a text box shows, as above. *)
