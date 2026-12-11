(** Reader: a Poké Mart's screens (1080p; tested on English Violet): the clerk's
    menu with its cursor on "I'd like to buy", and the buying list with its
    cursor's row. GamePilot's own: the fork's Mass Purchase
    (PokemonSV_MassPurchase.cpp) starts on the list and reads neither. *)

val list_rows : int
(** The rows the list shows at once: 10. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** {!Talk_menu.probes} (the clerk's menu), and the list's footer, bar and rows'
    colours. *)

val clerk_on_buy : Effects.measurements -> bool
(** The clerk's menu with its cursor on "I'd like to buy"
    ({!Talk_menu.on_top_row}) and no list behind. *)

val list_row : Effects.measurements -> int option
(** The list's cursor row, 0 at the top; [None] on any other screen. The
    quantity box, the price line with its pay prompt and a full bag's dialog
    keep the list shown. *)
