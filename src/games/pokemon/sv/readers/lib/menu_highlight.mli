(** Reader: the main menu open, by its yellow highlight wherever the cursor is
    (1080p): on the lead party card (a strip right of the Pokémon's name, x 250
    to 330, y 175 to 200), on any party card ({!Main_menu.party_cursor}), or on
    one of the first three rows at the right (x 1700 to 1780, y 265 to 295, then
    80 lower each). The lead's own strip stays as it was, so a wire log recorded
    before the other cards were read replays the same. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The four strips' colours and {!Main_menu.party_probes}. *)

val shown : Effects.measurements -> bool
(** One strip solid yellow ({!Menu_colors.yellow}, its channels' spreads summing
    to 16 at most), the lead party card's strip yellow with a name or icon over
    it (any spread, its blue 30 at most), or the cursor on a party card. *)

val on_lead_card : Effects.measurements -> bool
(** The highlight on the lead party card ({!shown}'s read of its strip): the
    main menu's cursor on party slot 1. *)
