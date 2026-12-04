(** The Cortondo Olive Roll minigame course, ported from
    [VideoGames/PokemonSV/Programs/AutoStory/PokemonSV_AutoStory_Segment_11.cpp]
    in the fork.

    Deliberate differences from the fork: does not change the Switch system
    clock to 5:45 am (relying on {!Sv_readers.Olive_detector}'s four green RGB
    bands across lighting conditions); extends section 1's push budget to 7.2 s
    so the olive reaches the east wall before turning north; and extends section
    3b's south step to 1.2 s so section 4 starts behind the olive. *)

val run : Olive_roll.game_steps -> (unit, Engine_run.Failure.cause) result
(** Runs sections 1 through 4.2 inside the Olive Roll arena until the olive
    crosses the finish line and the minimap disappears. *)
