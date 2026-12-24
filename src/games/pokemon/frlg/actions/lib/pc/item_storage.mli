(** The PC's item storage: from the overworld facing a Pokémon Center's PC,
    PLAYER'S PC, ITEM STORAGE, WITHDRAW ITEM ({!Pc_box.open_menu}); its list
    read to CANCEL, and an item withdrawn by a count set in the quantity box
    ({!Quantity_box}). For frlg.ace (docs/design/frlg/FRLG-ACE-Execution.md),
    whose code writes its item into slot 30 of this storage. From pret
    pokefirered item_pc.c ([ce6406d]); labels and item names are matched in
    English ({!Frlg_text.Item_pc_lines}). New, not in the fork, which never
    opens it. *)

(** What one list row shows. *)
type row =
  | Item of { named : bool; count : int }
      (** An item and its count; [named] when the name read is the one asked
          about. *)
  | Cancel  (** The list's last row. *)

type game_steps = {
  open_withdraw : unit -> unit;
      (** From the overworld facing the PC to WITHDRAW ITEM's list, its cursor
          on the top row. *)
  read_row : int -> string -> row option;
      (** Shown row [i] (0..5), read against this item name. *)
  cursor_row : unit -> int option;  (** The list's arrow, 0..5. *)
  press : Wire.button -> unit;  (** A press and its wait. *)
  await_quantity : unit -> bool;  (** The quantity box shows. *)
  read_quantity : unit -> int option;  (** The quantity box's number. *)
  wait : int -> unit;  (** Milliseconds, nothing pressed. *)
  close : unit -> unit;  (** B out to the overworld. *)
}
(** What the item storage reads and presses in the game. *)

type stock = {
  items : int;  (** Rows before CANCEL: the stacks stored. *)
  stacks : (int * int) list;
      (** The asked item's stacks: list row (from 0) and count, top first. *)
  cursor : int;  (** The list row the cursor was left on. *)
}
(** The list as {!scan} read it. *)

val slots : int
(** 30: [PC_ITEMS_COUNT]. *)

val scan : game_steps -> string -> stock
(** From the list's top, every row read down to CANCEL: DOWN only once a row is
    below the six shown, so the cursor stays on the top row of a short list.
    Fails as [item_storage_unread] on a row that reads as neither an item with a
    count nor CANCEL. *)

val max_quantity_presses : int
(** 200: more than any count needs (999 from 1 is one press; 990 from 1 is ten).
*)

val withdraw : game_steps -> log:(string -> unit) -> string -> int -> unit
(** {!scan}, then [count] withdrawn from the first stack holding as many; a
    quantity that does not read is looked at again. Fails as {!scan}, or
    [item_storage_missing], [item_storage_cursor], [item_storage_no_quantity] or
    [item_storage_quantity]. *)

(** What stack count {!check} requires for the named item. *)
type check_count =
  | Any  (** Only checks that item storage has a free slot. *)
  | Exact of int  (** Requires a stack with exactly [n] of the item. *)
  | At_least of int  (** Requires a stack with at least [n] of the item. *)

val check : game_steps -> log:(string -> unit) -> string -> check_count -> unit
(** {!scan}; fails as [item_storage_full] with {!slots} items or more, and as
    [item_storage_missing] when no stack matches {!check_count}. *)

val screen_game_steps : log:(string -> unit) -> game_steps
(** The item storage's steps on mGBA's timings, on {!Frlg_readers.Pc_screen}'s
    and {!Frlg_readers.Item_pc_screen}'s probes: rows read against the item and
    CANCEL ({!Frlg_text.Item_pc_lines.row}), with their counts. *)

val item_name : string -> string option
(** The name the list shows for a slug (["master-ball"]: ["MASTER BALL"]), from
    the game's item names; [None] for a slug no item is named. *)

val handlers :
  log:(string -> unit) -> (string * Pokemon_engine.Game.game_action) list
(** [check_item_storage], args
    [{"item": <slug>, "count"?: <n>, "at_least"?: <n>}], and
    [withdraw_from_item_storage], args [{"item": <slug>, "count": <n>}]: both
    from the overworld facing the PC and back there, the PC closed. *)
