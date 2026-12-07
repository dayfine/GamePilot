(** Where the PC's item storage prints its text, in game pixels: pokefirered
    item_pc.c. New, not in the fork. The rows are sized for the English item
    names and CANCEL, the × and the quantity placed by English widths: another
    language's game needs its own. *)

val row : int -> Text_lines.t
(** Row [i] (0..5) of the PC's item storage list (WITHDRAW ITEM): item names and
    CANCEL ([ItemPc_BuildListMenuTemplate]). *)

val count_digit : int -> int -> Text_lines.t
(** [count_digit row k]: digit [k], counted from the right (0: ones), of the
    count on item storage row [row] ([ItemPc_ItemPrintFunc]'s ["×<count>"], in
    the small font). *)

val quantity_digit : int -> Text_lines.t
(** Digit [k] (0: hundreds) of WITHDRAW's quantity box
    ([UpdateWithdrawQuantityDisplay]'s ["×NNN"], leading zeros, small font). *)

val menu_row : int -> Text_lines.t
(** Row [i] of the player's PC's menus on the way to the list: its own and ITEM
    STORAGE's. Where {!Text_lines.pc_menu_row} is, but 92 pixels wide: the first
    menu's right frame falls inside that line's 104. *)
