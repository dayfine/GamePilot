(** Readers: the bag, its open pocket and its cursor row. Ported from the fork's
    Menus/PokemonFRLG_BagDetector (the screen) and
    Menus/PokemonFRLG_ItemListReader (the cursor, through {!Cursor_column}). The
    pocket is GamePilot's own (the fork counts presses instead): read from the
    red arrows beside it toward the pockets it can turn to. *)

type pocket = Items | Key_items | Poke_balls

val pocket_name : pocket -> string
val probes : Wire.probe_spec list

val cursor : Cursor_column.t
(** The six rows the list shows, left of the item names. *)

(** {1 Thresholds} *)

val min_arrow_share : float
(** A pocket arrow shows when this share of its box is the arrow's red.
    Measured: 0.16-0.24 with the arrow on Switch and mGBA, 0 without (also while
    a message or an item's action menu shows: the arrows hide). *)

val max_shadow_distance : float
(** {!item_menu} holds the bag's grey shadow within this distance of an even
    grey in channel shares, tighter than the bag's 0.25: the bag reads 0.023 at
    most shifted, One Island's harbor sea 0.219 at least. *)

val min_box_sum : float
(** {!item_menu} holds the bag's shadow, underline and top frame each to at
    least this channel sum: a near-black box has no hue to read. The bag reads
    392 at least shifted, near-black Start menu boxes 33 at most. *)

(** {1 Readers} *)

val bag_open : Effects.measurements -> bool

val item_menu : Effects.measurements -> bool
(** An item's own menu shows over the bag: the bag's shadow, underline and top
    frame show, but not the list's right frame (the menu covers it) nor either
    pocket arrow. *)

val pocket : Effects.measurements -> pocket option
(** While the bag shows; [None] for no arrow either side. *)

val cursor_row : Effects.measurements -> int option
(** The cursor's row of the six shown, 0 at the top, while the bag shows. A menu
    or a message over the list's bottom does not hide it. *)
