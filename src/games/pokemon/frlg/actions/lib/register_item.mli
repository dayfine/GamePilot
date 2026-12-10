(** A key item registered on SELECT from the bag (pokefirered src/item_menu.c,
    Task_ItemMenuAction_ToggleSelect: REGISTER and DESELECT toggle it). The fork
    has no such action. Idempotent: whatever the save had on SELECT (a BICYCLE
    there turns every Super Rod cast into a bike ride), the item is on SELECT
    after it. *)

val register_row : int
(** REGISTER (or DESELECT) in a key item's menu: 1. *)

val toggled : registered:string option -> string -> string option
(** The registered item after REGISTER or DESELECT on this item. *)

val after_toggles : registered:string option -> string list -> string option
(** The registered item after {!toggled} on these items in order. *)

val register_in_menu : string -> unit
(** Once the item's menu shows ({!Bag_items.choose_in_item_menu}): DOWN to
    REGISTER, A, then the item list back (the pocket's arrows read again). Fails
    as [no_item_menu] or [no_bag]. *)

val register : log:(string -> unit) -> string -> unit
(** From the overworld to the overworld: another key item toggled, then this
    one. Fails as [not_key_item] (before any press), [no_other_key_item], as
    {!Bag_items.open_pocket_top}, {!Bag_items.select}, {!register_in_menu}, or
    as [not_closed]. *)
