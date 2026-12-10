(** A medicine from the battle's Bag used on the member on the field, found by
    its name in the Items pocket, not by a fixed row: the pocket's order is the
    save's own. The flow follows pokefirered's src/item_menu.c and
    src/party_menu.c ([ItemUseCB_Medicine]). GamePilot's own: the fork's FRLG
    catch uses no medicine. English item names only. *)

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

val use_on_active :
  log:(string -> unit) ->
  string ->
  (outcome, Pokemon_engine.Failure.cause) result
(** From the action menu: the named medicine (["full-restore"]) used on the
    member on the field, back to the battle. Fails with the Bag's causes
    ({!Bag_items}), [no_party], [medicine_not_used] (the list kept its prompt)
    or [medicine_no_battle]. *)
