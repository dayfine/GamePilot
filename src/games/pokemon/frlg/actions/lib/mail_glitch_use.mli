(** The game actions that use the Mail Glitch (docs/mail-glitch-use.md).

    - ["check_party_marks"], args ["marks"] (per slot: {!mark_of_name}): the
      fork's Programs/MailGlitch/PokemonFRLG_MailGlitchActions.cpp check.
    - ["read_glitched_mail"], args ["species"] or ["target_slot"], ["word"]:
      Retro Mail given, the editor's field 1 must read ["word"] (proof A, kept
      as [proof-a.png]). Not in the fork.
    - ["move_item_to_top"], args ["item"]. Not in the fork.
    - ["duplicate_item"]: {!Item_duplication.run} ({!duplication_plan}). *)

val mark_of_name : string -> Frlg_readers.Party_menu.mark option
(** ["held_item"], ["mail"], ["none"]. *)

val name_of_mark : Frlg_readers.Party_menu.mark -> string
(** The inverse of {!mark_of_name}: a plan's name for the mark. *)

val read_marks : log:(string -> unit) -> Frlg_readers.Party_menu.mark list
(** The party opened, read after {!Party_actions.party_settle_ms}, each member's
    mark from slot 1 ({!Frlg_readers.Party_menu.members} of them), the party
    closed through its fade ({!Menu_input.close_through_fades}):
    [check_party_marks]'s read, also the [marks] postcondition's. *)

val marks_mismatch :
  Frlg_readers.Party_menu.mark list ->
  read:(int -> Frlg_readers.Party_menu.mark) ->
  string option
(** [None] when slot [i] (from 1) reads the [i]-th mark; else the first slot
    that does not: ["slot 2 shows none, not mail"]. *)

val duplication_plan :
  options:Run_options.t ->
  where:string ->
  Json_field.obj ->
  (Item_duplication.plan, string) result
(** Decodes [duplicate_item]'s args (["item"], ["count"], ["word"]), overriding
    [rounds] with the ["candies"] integer option when [item = "rare-candy"] and
    [options] provides it. *)

val handlers :
  log:(string -> unit) ->
  party:Party_roster.t ref ->
  options:Run_options.t ->
  (string * Pokemon_engine.Game.game_action) list
(** The four actions above, by name. *)
