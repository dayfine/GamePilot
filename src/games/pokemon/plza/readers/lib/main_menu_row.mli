(** Reader: which of the main menu's rows (X: Boxes, Satchel, Pokédex, ..., Link
    Play last) is highlighted, and which of the six party cards on its right
    hold a Pokémon. A row is highlighted when its band is the whitest and the
    menu shows ({!Main_menu.shown}: a white fade or text box has a white band
    too); a card holds a Pokémon when its HP bar is green. The sixth row (Link
    Play) shows only once Mable's research reward is claimed; whether its button
    is drawn is read, not its name, so any language reads the same. *)

val rows : int
(** 6. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** {!Main_menu}'s, the six bands', the sixth row's edges' and the six HP bars'
    probes, for a game picture at [picture] in the frame. *)

val link_play_probes : picture:Wire.box -> Wire.probe_spec list
(** The six bands' probes and the sixth row's edges': with {!Main_menu}'s
    subscribed (as the story's screen read has them), enough for {!highlighted}
    and {!link_play_shown}. *)

val highlighted : Effects.measurements -> int option
(** The highlighted row, 0 the top; [None] when the main menu does not show, no
    band is over 0.45 white or a probe is missing. *)

val link_play_step : Effects.measurements -> float option
(** The sixth row's edge step, as above; [None] when a probe is missing. *)

val link_play_shown : Effects.measurements -> bool
(** The main menu shows ({!highlighted}) with its sixth row's button: an edge
    step of 13 or more. A read just after X can come while the menu slides in,
    its sixth row not yet drawn: a caller gives it time. *)

val white_shares : Effects.measurements -> float list
(** Each band's white share, top first (0 for a missing probe). *)

val green_shares : Effects.measurements -> float list
(** Each card's HP bar's green share, left first (0 for a missing probe). *)

val card_green : Effects.measurements -> int -> bool
(** Card [k] (0 the first) shows a green HP bar: half its strip green. *)

val card_empty : Effects.measurements -> int -> bool
(** Card [k] shows no HP bar: under 0.05 of its strip green. A Pokémon whose bar
    is yellow or red also reads so; the steps that use it read a fresh gift's
    card, at full HP. *)
