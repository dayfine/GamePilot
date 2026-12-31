(** The game's {!Rare_candy.game_steps}, and the party menu's
    {!Level_up.game_steps} in them, read and answered as upstream's
    Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp does after a Rare
    Candy (its Inference/Dialogs/PokemonFRLG_PartyDialogs.cpp,
    PokemonFRLG_BattleDialogs.cpp and
    Inference/Menus/PokemonFRLG_BagDetector.cpp). Unlike the C++, which mashes
    B, text is pressed with A, so an evolution the plan lets run goes on. Needs
    {!Menu_input.probes} and {!probes} subscribed. *)

val probes : Wire.probe_spec list
(** {!Frlg_readers.Party_dialogs}', {!Frlg_readers.Party_menu}',
    {!Frlg_readers.Bag_screen}', the shared level-up screens'
    ({!Frlg_readers.Level_up_screens.probes}) and the white text box's
    ({!Frlg_readers.Dialog}). *)

val party_menu : Frlg_readers.Level_up_screens.context
(** The party menu's screens: its stats window and YES/NO box
    ({!Frlg_readers.Party_dialogs}), and the bag (no item menu over it) where it
    ends. *)

val classify :
  Effects.measurements -> Frlg_readers.Level_up_screens.screen option
(** {!Frlg_readers.Level_up_screens.classify} on {!party_menu}. *)

val stray_item_menu : Effects.measurements -> bool
(** The bag with an item's menu open over it, which a late A opens on RARE CANDY
    after the stats window closed: the party menu's steps close it with B and
    take it as {!Pokemon_battle.Level_up.Back}. *)

val still_ms : int
(** 1500 ms. *)

val evolution_hold_ms : int
(** 12 s: the scene's start (its message, the cry, the intro sound, the
    sparkles) lasts some seconds before the sprites cycle. Unmeasured. *)

val party_menu_game_steps :
  log:(string -> unit) -> Pokemon_battle.Level_up.game_steps
(** The party menu's {!Pokemon_battle.Level_up.game_steps}: a stats window
    pressed through (both pages) is one {!Pokemon_battle.Level_up.Stats};
    {!Pokemon_battle.Level_up.Back} is the bag. *)

val choose_party_slot : slot:int -> unit -> unit
(** After USE on an item for a member: the party read, the slot (from 1) chosen,
    and A retried until the party takes it (a message, a level-up screen or the
    party gone). Fails by raising as {!Menu_input} steps do: run it through
    {!Menu_step.result}. Also the evolution stones' ({!Evolution_stone_steps}).
*)

val make : log:(string -> unit) -> Rare_candy.game_steps
(** The Rare Candy action's {!Rare_candy.game_steps} over the bag, party menu
    and {!party_menu_game_steps}. *)
