(** The game's {!Rare_candy.game_steps}, and the party menu's
    {!Level_up.game_steps} in them: the bag opened to Rare Candy
    ({!Bag_items.open_to_item}), USE ({!Bag_items.use_selected}) and the party
    slot chosen with A retried until the party accepts it, then what follows
    read and answered as upstream's
    Programs/RngManipulation/PokemonFRLG_RngNavigation.cpp does after a Rare
    Candy: the stats window and the party's YES/NO box
    ({!Frlg_readers.Party_dialogs}; its Inference/Dialogs/
    PokemonFRLG_PartyDialogs.cpp), the evolution scene ({!Level_up_screens}; a
    battle dialog to it, Inference/Dialogs/PokemonFRLG_BattleDialogs.cpp) and
    the bag ({!Frlg_readers.Bag_screen}; Inference/Menus/
    PokemonFRLG_BagDetector.cpp). The list to forget from is worked as the
    battle's ({!Frlg_battle.Battle_steps}): read by {!Summary_moves}, its cursor
    by {!Frlg_readers.Move_list_cursor}.

    Where it differs:
    - Text is pressed with A, never B (the C++ mashes B, which would cancel an
      evolution the plan lets run): on a page with its advance arrow at once, on
      a message with none ("... was elevated to Lv. 51.") once it has shown
      {!still_ms} with no box over it, so no A lands on a YES/NO box as it
      draws. An A that went to YES anyway shows the list, which the decisions
      take as {!Level_up.Forget_list}.
    - A cancel holds B for {!evolution_hold_ms} from the scene's first look: the
      game stops the evolution while B alone is held as the sprites cycle.
    - The bag closes through its fade ({!Menu_input.close_through_fades}): no B
      while the overworld's fade-in is still coming up.
    - The bag counts as open only with a pocket's arrows on screen, which the
      C++ bag check does not read: the dim uniform frame of the item-use
      animation passed the bag check alone, and the candy's next A then landed
      on the "no effect" text or pressed through an evolution.

    Run it with {!Menu_input.probes} and {!probes} subscribed. Its menu steps
    fail as a Result ({!Menu_step}), not by raising. *)

val probes : Wire.probe_spec list
(** {!Frlg_readers.Party_dialogs}', the shared level-up screens'
    ({!Level_up_screens.probes}) and the white text box's
    ({!Frlg_readers.Dialog}). *)

val party_menu : Frlg_battle.Level_up_screens.context
(** The party menu's screens: its stats window and YES/NO box
    ({!Frlg_readers.Party_dialogs}), and the bag (no item menu over it) where it
    ends. *)

val classify : Effects.measurements -> Pokemon_battle.Level_up.look option
(** {!Frlg_battle.Level_up_screens.classify} on {!party_menu}. *)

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
