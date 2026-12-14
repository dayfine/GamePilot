(** A medicine from the battle's Bag used on the member on the field (or a
    revive on a fainted member's row), found by its name in the Items pocket,
    not by a fixed row: the pocket's order is the save's own. The flow follows
    pokefirered's src/item_menu.c and src/party_menu.c ([ItemUseCB_Medicine]).
    GamePilot's own: the fork's FRLG catch uses no medicine. English item names
    only. *)

(** What became of a medicine asked for. *)
type outcome =
  | Used of { held : int option }
      (** Used on the member on the field; [held] is how many the pocket held
          before, as its row's count read ([None]: the count did not read). *)
  | Not_held
      (** The Items pocket lists none: the bag closed again, back on the action
          menu, no turn used. *)

val use_message_ms : int
(** How long the party list may keep its prompt after the member's A, while the
    HP bar fills a point a frame: 10 s. *)

(** Where the pocket's cursor is, for the medicine asked for. *)
type at_cursor =
  | Under_cursor of { held : int option }
      (** Its row reads the medicine: [held] as in {!outcome}. *)
  | Elsewhere  (** Its row reads another item, CANCEL or nothing. *)

type game_steps = {
  open_items : unit -> unit;
      (** From the action menu: BAG, the Items pocket, its cursor kept. *)
  read_cursor : string -> at_cursor;  (** The cursor's row read, no tap. *)
  search : string -> int option;
      (** From the list's top, the rows read down to the medicine: its count,
          [Some 0] when the list reaches CANCEL first
          ({!Bag_items.count_in_pocket}). *)
  close_bag : unit -> unit;  (** Back to the action menu. *)
  use_at_cursor : row:int -> string -> unit;
      (** A, USE, the party list's [row] (1: the member on the field), back to
          the battle. *)
  use_found : row:int -> string -> unit;
      (** As [use_at_cursor], once the cursor is moved onto the medicine from
          the list's top ({!Bag_items.select}). *)
}
(** What the use reads and does in the battle's Bag. *)

val console_game_steps : game_steps
(** The Bag on the console, as pokefirered draws it. *)

val use : game_steps -> log:(string -> unit) -> ?row:int -> string -> outcome
(** The named medicine (["full-restore"]) from the action menu, on the party
    list's [row] in battle order (1, the member on the field, by default):
    straight to USE when the cursor's row reads it (a repeat use in the battle,
    the pocket's cursor kept), else searched from the list's top. *)

val use_on_row :
  log:(string -> unit) ->
  row:int ->
  string ->
  (outcome, Pokemon_engine.Failure.cause) result
(** {!use} on {!console_game_steps} on the party list's [row] (a revive on a
    fainted member), as a Result like {!use_on_active}. Unchecked on the
    console: whether the party list's cursor reader reads a fainted member's row
    selected. *)

val use_on_active :
  log:(string -> unit) ->
  string ->
  (outcome, Pokemon_engine.Failure.cause) result
(** {!use} on {!console_game_steps} as a Result: back to the battle, or failed
    with the Bag's causes ({!Bag_items}), [no_party], [medicine_not_used] (the
    list kept its prompt) or [medicine_no_battle]. *)
