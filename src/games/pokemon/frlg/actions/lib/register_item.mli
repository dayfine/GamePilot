(** A key item registered on SELECT from the bag: the Key Items pocket, the item
    selected, A, REGISTER (row 1 of its menu: USE, REGISTER, CANCEL). In
    pokefirered (src/item_menu.c, the REGISTER action) the choice toggles
    [gSaveBlock1Ptr->registeredItem]: the item becomes the registered one, or,
    if it already was, none is. The menu then closes back to the item list. New
    for 09-shiny-shellder, which fishes with SELECT on the Super Rod
    ({!Wild_rng_steps}); the fork has no such action.

    Limit: not idempotent. The list draws a SELECT tag beside the registered
    item, but no reader reads it yet ({!Frlg_readers.Bag_screen} reads the
    pocket arrows, the cursor and the item menu only), so this cannot tell an
    item already registered and would unregister it. A checkpoint runs it from a
    start state where the item is not registered (a retry restarts from that
    save, so it stays safe); a plan must not run it twice, nor on a save where
    the item may be registered already. *)

val register_row : int
(** REGISTER in a key item's menu: 1. *)

val register_in_menu : string -> unit
(** Once the item's menu shows ({!Bag_items.choose_in_item_menu}): DOWN to
    REGISTER, A, then the item list back (the pocket's arrows read again). Fails
    as [no_item_menu] or [no_bag]. *)

val register : log:(string -> unit) -> string -> unit
(** From the overworld: the item's pocket opened and the item selected
    ({!Bag_items.open_to_item}), A, {!register_in_menu}, the bag closed, its
    fade-in over ({!Menu_input.await_fade_in}), the talk settle. Fails as
    [not_key_item] for an item outside the Key Items pocket (checked before
    anything is pressed), as {!Bag_items.open_to_item} does, or as
    {!register_in_menu} and [not_closed]. *)
