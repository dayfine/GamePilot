(** {!Field_move_use.game_steps} on the console. Ported from the fork's
    [ConsolePartyScreens] (Programs/AutoStory/PokemonFRLG_AutoStorySummary.cpp,
    [console_party_screens()]): its steps, presses and timings as written,
    reading the party with {!Frlg_readers.Party_menu} and the member's menu with
    {!Frlg_readers.Member_menu} where the fork uses its party watchers. The
    caller has {!Menu_input.probes} and {!Frlg_readers.Member_menu.probes}
    subscribed.

    - Opening the party: START, POKéMON ({!Party_actions.open_party}, the fork's
      [open_party_menu_from_overworld()]), LEFT to put the cursor on the lead,
      then the members counted ({!Frlg_readers.Party_menu.members}, the fork's
      [detect_last_occupied_party_slot()] + 1).
    - A member's menu: the cursor moved by counted DOWN or UP taps (160 ms held,
      400 ms after) from the slot it is on, A, the menu awaited for 5 s, then
      500 ms for it to finish drawing.
    - Closing it: B once, then the menu looked for every 100 ms, 30 times (3 s)
      until it is gone.

    Where we differ: back to the overworld is {!Menu_input.close_to_overworld}
    (B until the overworld is still) instead of the fork's
    [mash_until_overworld()] (20 s of [advance_text()]); the fork's
    [open_party()] also refuses a Start menu with no POKéMON, which GamePilot's
    Start menu reader fails on as [no_party]; a menu not read is logged, but no
    debug image is dumped. *)

val make : log:(string -> unit) -> Field_move_use.game_steps
(** The steps for one use: the party cursor is tracked from {!open_party} on. *)
