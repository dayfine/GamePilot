(** Back to PLZA's latest autosave: close the game from HOME, start it from
    HOME's first tile ({!Switch.Game_entry}) and press through the title into
    the game. Port of the reload of PokemonLZA_AutoStoryConsoleBackend.cpp, with
    NintendoSwitch_GameEntry.cpp and PokemonLZA_GameEntry.cpp.

    Where it differs: the fork finds PLZA's tile among HOME's first 8 by OCR;
    here it is the first tile (the game just closed was played last). The fork's
    title loop has no bound; here 10 rounds, then an error. *)

val tile_color : Switch.Home_screen.tile_color
(** {!Plza_readers.Switch_home_tile.tile_color}. *)

val reload : log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** In the effect context, with {!Live_story_screen.probes} subscribed. *)
