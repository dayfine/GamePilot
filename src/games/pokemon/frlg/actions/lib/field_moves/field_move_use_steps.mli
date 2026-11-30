(** {!Field_move_use.game_steps} on the console: the fork's
    [console_party_screens()]
    (Programs/AutoStory/PokemonFRLG_AutoStoryPartyRoster and its console
    screens), on GamePilot's party readers ({!Frlg_readers.Party_menu},
    {!Frlg_readers.Member_menu}) and menu presses ({!Party_actions},
    {!Menu_cursor}). The caller has {!Frlg_readers.Member_menu.probes}
    subscribed. *)

val make : log:(string -> unit) -> Field_move_use.game_steps
(** The steps, each a menu action whose failure is logged. *)
