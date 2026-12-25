(** Whether the game on the tile under HOME's cursor is open: HOME writes a
    closed game's title too, so X asks to close it, and B leaves the question.
    New here, no fork code. *)

val under_cursor : unit -> (bool, string) result
(** From a lit HOME, back on it: [true] when X brought up the "Close software?"
    popup ({!Close_game_popup}), [false] when two X brought up nothing, an error
    when B did not take the popup away. The caller subscribes {!Home_screen}'s
    probes and the popup's. *)
