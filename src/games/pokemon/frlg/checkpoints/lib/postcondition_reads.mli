(** FireRed's reader of a plan's postconditions
    ({!Pokemon_engine.Postcondition_check}): what the plan states, each read
    through its own menu from the overworld and back to it (the party's
    summaries, the Coin Case, the Trainer Card, the bag, the party menu's
    held-item marks). Story flags are not read, so not checked. A read that
    fails is logged and leaves its postconditions not read. *)

val observe :
  log:(string -> unit) ->
  Pokemon_engine.Postconditions.t ->
  Pokemon_engine.Postcondition_check.observed

val at_start :
  log:(string -> unit) ->
  Pokemon_engine.Postconditions.t ->
  Pokemon_engine.Postcondition_check.start
(** Reads now, at the checkpoint's start, what a promise of a change
    ({!Engine_postcondition.Money.Spent}, {!Engine_postcondition.Count.Gained})
    is checked against; nothing for a plan with no such promise. A read that
    failed stays unread, so its promise is not checked. *)

val party_summary : log:(string -> unit) -> Room_policy.member list option
(** Every member's species, level and moves ({!Frlg_actions.Party_summary}),
    from the overworld and back to it; [None] when the read failed. *)

val party_after :
  log:(string -> unit) -> known:int -> (int * Room_policy.member list) option
(** The party menu's member count and the members after the first [known]
    ({!Frlg_actions.Party_summary.read_after}); [None] when the read failed. *)

val party_unless_unchanged :
  log:(string -> unit) ->
  kept:Frlg_readers.Party_menu_text.t option ->
  Frlg_actions.Party_summary.menu_read option
(** The party menu's look, and every member unless it looks as [kept]
    ({!Frlg_actions.Party_summary.read_unless_unchanged}); [None] when the read
    failed. *)

val trainer_card :
  log:(string -> unit) -> Frlg_readers.Trainer_card_front.t option
(** The badges and stars on the Trainer Card's front
    ({!Frlg_actions.Trainer_card_badges}), from the overworld and back to it;
    [None] when they did not read. *)
