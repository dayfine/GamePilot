(** A story battle fought to its end: the plan's [story_battle]. Ported from
    PokemonLZA_AutoStoryActionTable.cpp, PokemonLZA_AutoStoryConsoleActions.cpp
    and PokemonLZA_TrainerBattle.cpp.

    Where it differs: a black fade with the lead's HP near empty fails
    [battle_lost]; tied-effectiveness moves rotate round-robin instead of always
    picking slot 0; and ZL is held with no 200 ms release gap between hits
    (releasing only on a miss so N-to-1 battles still re-acquire targets). *)

val run : Steps.game_steps -> Steps.outcome
(** The story battle, fought to its end as above. *)

val attempt_one_attack :
  ?last_move:int ref -> Steps.game_steps -> int ref -> bool
(** One attack of the fight: ZL held up to 1 s for the move symbols, the most
    effective move pressed as they show (breaking ties round-robin after
    [last_move]). Whether a move went; [misses] counts misses in a row, and from
    the third the camera turns left while ZL is mashed. *)
