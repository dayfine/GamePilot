(** {!Minigame_loop} over the mining wall ({!Mining_minigame}): one wall played
    on the console ({!Bdsp_actions.Mining_play}) or offline
    ({!Mining_simulator}). *)

include module type of Minigame_loop.Make (Mining_minigame)
