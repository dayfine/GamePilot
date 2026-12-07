(** Reader: the PC's item storage (PLAYER'S PC, ITEM STORAGE, WITHDRAW ITEM):
    its orange label, the list's arrow and the quantity box. New, not in the
    fork, which never opens it; placed from pokefirered item_pc.c
    ([sWindowTemplates]). The item names, counts and the quantity are text
    ({!Frlg_text.Item_pc_lines}). *)

val probes : Wire.probe_spec list
(** The label's, the arrow column's and the quantity arrow's. *)

val shown : Effects.measurements -> bool option
(** The orange label fills at least {!min_label_share} of its box (x 8-39, y
    8-39). *)

val min_label_share : float
(** 0.4: the label's orange (231, 132, 41) fills 0.54 on mGBA; the PC menus over
    the overworld 0. *)

val label_orange : Color_count.range
(** Red 200..255, green 100..165, blue 0..80. *)

val cursor_row : Effects.measurements -> int option
(** The list's arrow row (0..5 of the shown rows) ({!Cursor_column} over x 57-63
    of each row). The arrow stays, hollow, while the item's menu or the quantity
    box shows. *)

val quantity_shown : Effects.measurements -> bool option
(** The quantity box's up arrow (item_pc.c
    [ItemPc_PlaceWithdrawQuantityScrollIndicatorArrows]) fills at least
    {!min_quantity_arrow} of x 204-217, y 114-124 in {!arrow_orange}. The box's
    white is no sign: the item's menu and the messages are white there too. *)

val arrow_orange : Color_count.range
(** Red 220..255, green 40..130, blue 0..60: the arrow's (255, 82, 0). *)

val min_quantity_arrow : float
(** 0.12: 0.27 with the box on mGBA (the arrow bobs), 0 without. *)

val rows : int
(** 6. *)
