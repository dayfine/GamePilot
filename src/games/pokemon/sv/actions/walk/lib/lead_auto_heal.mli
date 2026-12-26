(** The lead healed by SV's Auto Heal (Minus on the main menu's lead card: the
    Bag's items used on it), ported from the fork's
    [auto_heal_from_menu_or_overworld] (PokemonSV_Battles.cpp) with party slot
    0, back to the overworld. Where it differs: once healed, the lead's card is
    read, and a fainted Pokémon's empty bar
    ({!Sv_readers.Main_menu.party_fainted}) fails [lead_fainted]: Auto Heal had
    nothing to revive it with. The fork reads no HP. *)

type game_steps = {
  menu : Overworld_menu.game_steps;
      (** The overworld, the main menu and dialog read; presses, the clock,
          failures and the log. *)
  move_to_lead_card : unit -> (unit, string) result;
      (** With the main menu open, the cursor to the lead's card
          ({!live_move_to_lead_card}). *)
  read_lead_fainted : unit -> bool option;
      (** Whether the lead's card shows a fainted Pokémon's bar; [None] when not
          read ({!live_read_lead_fainted}). *)
}
(** What healing the lead reads and does in the game. *)

val run : game_steps -> (unit, Engine_run.Failure.cause) result
(** From the overworld (or the main menu), the lead Auto Healed and the
    overworld back. [lead_fainted] when the lead's card still shows fainted
    after; [auto_heal_failed] when the cursor misses the lead's card, past 5
    minutes, or after 60 s unread. An unread HP bar is not taken as fainted. *)

val after_flee :
  game_steps ->
  wild:Sv_rules.Walk_args.wild ->
  Wild_flee.fled ->
  (unit, Engine_run.Failure.cause) result
(** {!run} when the lead fainted on a walk that fights its wild battles. A walk
    that runs from them goes on at once with its lead fainted: the next battle
    opens with the next Pokémon. *)

val live_move_to_lead_card : unit -> (unit, string) result
(** {!Sv_actions.Main_menu_cursor.to_lead_card}, reading the main menu by the
    walk's held probes ({!Sv_readers.Menu_highlight.probes}). *)

val live_read_lead_fainted : unit -> bool option
(** {!Sv_readers.Main_menu.party_fainted} of the lead's card on a fresh frame.
*)
