(** A key item registered on SELECT from the bag: the Key Items pocket, the item
    selected, A, REGISTER (row 1 of its menu: USE, REGISTER, CANCEL). In
    pokefirered (src/item_menu.c, the REGISTER action) the choice toggles
    [gSaveBlock1Ptr->registeredItem]: the item becomes the registered one, or,
    if it already was, none is. The menu then closes back to the item list. New
    for 09-super-rod, which registers the Super Rod right after the Fishing
    Guru's brother gives it, for 10-shiny-shellder to fish with SELECT
    ({!Wild_rng_steps}); the fork has no such action.

    Limit: not idempotent. The list draws a SELECT tag beside the registered
    item, but no reader reads it yet ({!Frlg_readers.Bag_screen} reads the
    pocket arrows, the cursor and the item menu only), so this cannot tell an
    item already registered and would unregister it. So a plan registers an item
    only where it was just received, under the same skip as receiving it
    (09-super-rod: [bag_has_item:super-rod:1]), never in a checkpoint that
    starts anywhere; a retry restarts from the save before it, so it stays safe.
*)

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
