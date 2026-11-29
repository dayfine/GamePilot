(** FireRed's reader of a plan's postconditions
    ({!Pokemon_engine.Postcondition_check}): what the plan states, each read
    through its own menu from the overworld and back to it in control. The party
    in one pass over the members' summaries ({!Frlg_actions.Party_summary.read},
    the start menu opened once): each member's species, its level on the info
    page when a level is promised for its species, its moves on the moves page
    when moves are, every member of a promised species read, so a promise passes
    on any of them. The coins by the Coin Case ({!Frlg_actions.Coin_case}), the
    money by the Trainer Card ({!Frlg_actions.Trainer_card_money}), each item's
    count by its row in the bag ({!Frlg_actions.Bag_items.count}), each member's
    held-item mark on the party menu
    ({!Frlg_actions.Mail_glitch_use.read_marks}). Not read (so not checked):
    story flags. A read that fails (a menu that did not show, no Coin Case) is
    logged, leaves its postconditions not read, and B is pressed through what it
    left open back to the overworld for the next; a member's level or moves that
    did not settle leave that member's entry out. *)

val observe :
  log:(string -> unit) ->
  Pokemon_engine.Postconditions.t ->
  Pokemon_engine.Postcondition_check.observed

val at_start :
  log:(string -> unit) ->
  Pokemon_engine.Postconditions.t ->
  Pokemon_engine.Postcondition_check.start
(** Reads now, at the checkpoint's start, what a promise of a change needs: the
    money for a promise of the money spent
    ({!Engine_postcondition.Money.Spent}), the coins and each item promised as
    gained ({!Engine_postcondition.Count.Gained}), each as at the end, from the
    overworld and back to it; nothing for a plan with no such promise. With no
    Coin Case in the bag the coins at the start are 0. A read that failed stays
    unread, so its promise is not checked. *)

val party_summary : log:(string -> unit) -> Room_policy.member list option
(** Every member's species, level and moves ({!Frlg_actions.Party_summary}),
    from the overworld and back to it; [None] when the read failed. *)

val trainer_card :
  log:(string -> unit) -> Frlg_readers.Trainer_card_front.t option
(** The badges and stars on the Trainer Card's front
    ({!Frlg_actions.Trainer_card_badges}), from the overworld and back to it;
    [None] when they did not read. *)
