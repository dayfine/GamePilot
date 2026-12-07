(** Mable's research reward in her office: ported from
    PokemonLZA_AutoStoryConsoleActions.cpp, with the way from the overworld to
    the main menu from PokemonLZA_MenuNavigation.cpp and B out of the menu from
    PokemonLZA_AutoStoryScenes.cpp. Mable's Research is opened from the main
    menu ({!Main_menu_visit}) and her lines passed; [no_reward_lines] when none
    show (not in her office), [reward_lines_endless] when they do not end in 60
    s. *)

val run : Steps.game_steps -> Steps.outcome
(** The reward claimed as above, back on the overworld. *)
