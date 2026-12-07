(** Up a ladder to the roof, the plan's [climb_ladder]: ported from the ladder
    climb of PokemonLZA_AutoStoryScenes.cpp and the steps along a wall until a
    prompt of PokemonLZA_AutoStoryWalks.cpp. The run before it stops left or
    right of the ladder, so the player steps along the wall until "Climb Up"
    shows (only facing the ladder), presses through it
    ({!Talk_prompt.press_through}) and climbs. [ladder_not_found] when no step
    showed the prompt. *)

type game_steps = Talk_prompt.game_steps
(** What the climb reads and does: a prompt's. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** Up the ladder, as above. *)
