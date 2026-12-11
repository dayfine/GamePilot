(** A story battle fought to its end: the plan's [story_battle]. Ported from
    PokemonLZA_AutoStoryActionTable.cpp, PokemonLZA_AutoStoryConsoleActions.cpp
    and PokemonLZA_TrainerBattle.cpp.

    Differs from the fork: a low-HP black fade fails [battle_lost] unless
    [allow_loss] is [true]; tied moves rotate round-robin; ZL stays held across
    consecutive hits (releasing on misses for N-to-1 re-targeting). *)

val run : ?allow_loss:bool -> Steps.game_steps -> Steps.outcome
(** The story battle, fought to its end as above. With [allow_loss:true], a
    black fade at low HP is treated as a cutscene rather than [battle_lost]. *)

val attempt_one_attack :
  ?last_move:int ref -> Steps.game_steps -> int ref -> bool
(** One attack of the fight: ZL held up to 1 s for the move symbols, the most
    effective move pressed as they show (breaking ties round-robin after
    [last_move]). Whether a move went; [misses] counts misses in a row, and from
    the third the camera turns left while ZL is mashed. *)
