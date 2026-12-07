(** A key item registered on SELECT from the bag: in pokefirered
    (src/item_menu.c, REGISTER) the choice toggles
    [gSaveBlock1Ptr->registeredItem]. The fork has no such action.

    Not idempotent: no reader reads the SELECT tag beside a registered item, so
    an item already registered would be unregistered. A plan registers an item
    only right after receiving it, under the same skip, so a retry from the save
    before it stays safe. *)

val register_row : int
(** REGISTER in a key item's menu: 1. *)

val register_in_menu : string -> unit
(** Once the item's menu shows ({!Bag_items.choose_in_item_menu}): DOWN to
    REGISTER, A, then the item list back (the pocket's arrows read again). Fails
    as [no_item_menu] or [no_bag]. *)

val register : log:(string -> unit) -> string -> unit
(** From the overworld: the item selected ({!Bag_items.open_to_item}),
    {!register_in_menu}, the bag closed. Fails as [not_key_item] (outside the
    Key Items pocket, before any press), as {!Bag_items.open_to_item}, as
    {!register_in_menu}, or as [not_closed]. *)
