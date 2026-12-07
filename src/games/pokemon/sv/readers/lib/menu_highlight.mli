(** Reader: the main menu open, by its yellow highlight wherever the cursor is
    (console A, English, 2026-11-30, 1080p): on the lead party card at the
    menu's left (a strip right of the Pokémon's name, x 250 to 330, y 175 to
    200, about (246, 202, 0)) or on one of the first three rows at the right (x
    1700 to 1780, y 265 to 295, then 80 lower each). {!Main_menu.cursor} also
    needs the other rows slate, which they are not over a bright background (the
    translucent panel reads up to (96, 131, 152) over the sky). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The four strips' colours. *)

val shown : Effects.measurements -> bool
(** One strip solid yellow ({!Menu_colors.yellow}, its channels' spreads summing
    to 16 at most), or the lead party card's strip yellow with a name or icon
    over it (any spread, its blue 30 at most). *)

val on_lead_card : Effects.measurements -> bool
(** The highlight on the lead party card ({!shown}'s read of its strip): the
    main menu's cursor on party slot 1. *)
