(** The flags a plan's [skip_if] names, read from the screen when the event
    comes up, so a checkpoint resumes where the console is (the fork resumes by
    an option naming the action instead): ["talk_or_battle_shows"] (text, a
    choice, a tutorial card, a fade or the battle HUD), ["battle_shows"],
    ["party_bar_free"] (free control with a Pokémon in the party: the fork's
    free party bar, PokemonLZA_AutoStoryScreenPredicates.h, less the battle) and
    ["minimap:<name>"] (the minimap reads as that recorded one,
    {!Plza_readers.Minimap}). An unknown flag is logged and does not hold. *)

val known : string -> (unit, string) result
(** The flag is one of the above, its minimap a recorded one; else why not.
    Checked when the plan loads. *)

val holds : Plza_story.Steps.game_steps -> string -> bool
(** The flag holds on the screen now, read as above. *)
