(** Reader: the main menu open, by its yellow highlight wherever the cursor is
    (1080p): on the lead party card (a strip right of the Pokémon's name, x 250
    to 330, y 175 to 200), on any party card ({!Main_menu.party_cursor}), or on
    one of the first three rows at the right (x 1700 to 1780, y 265 to 295, then
    80 lower each). The lead's strip counts only with the lead's whole card lit
    ({!Main_menu.party_card}), as sand or a sunset sky light the strip alone; a
    wire log recorded before the cards' other boxes were probed reads the strip
    alone and replays the same. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The four strips' colours and {!Main_menu.party_probes}. *)

val shown : Effects.measurements -> bool
(** A row's strip solid yellow ({!Menu_colors.yellow}, its channels' spreads
    summing to 16 at most) with the other of rows 0 and 1 not yellow and read
    through the panel ({!Menu_colors.through_panel}), the lead party card lit
    ({!on_lead_card}), or the cursor on a party card. *)

val on_lead_card : Effects.measurements -> bool
(** The highlight on the lead party card: the main menu's cursor on party slot
    1, read by {!Main_menu.party_card}; from a wire log without the card's other
    boxes, the strip yellow, solid or with a name or icon over it (any spread,
    its blue 30 at most). *)
