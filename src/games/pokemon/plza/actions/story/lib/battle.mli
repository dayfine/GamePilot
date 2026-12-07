(** A story battle fought to its end: the plan's [story_battle]. Ported from
    PokemonLZA_AutoStoryActionTable.cpp, PokemonLZA_AutoStoryConsoleActions.cpp
    and PokemonLZA_TrainerBattle.cpp, with the fork's default battle AI (the
    most effective move, no plus moves). The battle ends at the first dialogue
    after an attack, so a story battle with several phases is one event each.

    Where it differs: a black fade with the lead's HP near empty fails
    [battle_lost], which does not repeat; the fork reads no loss. Another run of
    the checkpoint resumes from the screen by its events' [skip_if]. *)

val run : Steps.game_steps -> Steps.outcome
(** The story battle, fought to its end as above. *)

val attempt_one_attack : Steps.game_steps -> int ref -> bool
(** One attack of the fight (PokemonLZA_TrainerBattle.cpp): ZL held up to 1 s
    for the move symbols, the most effective move pressed as they show. Whether
    a move went; [misses] counts the misses in a row, and from the third the
    camera turns left while ZL is mashed. *)
