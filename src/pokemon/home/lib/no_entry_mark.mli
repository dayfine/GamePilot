(** Reader: the no-entry mark on HOME's box screen (the left pane,
    {!Box_view.Home_box}): a pink circle with a slash, drawn at the top right of
    a slot's icon when that Pokémon cannot enter the connected game. It matches
    the mark's shape, so red and pink Pokémon do not read as marked. *)

val probes : Effects.template_hash -> Wire.probe_spec list
(** One probe per slot of HOME's box, with the mark's template. *)

val marked : Effects.measurements -> Box_view.slot -> bool
(** The slot shows the mark: its probe scores {!max_score} or less. A slot of
    the game's box has no probe and never reads marked. *)

val max_score : float
(** 0.12. *)

val score : Effects.measurements -> Box_view.slot -> float option
(** The slot's probe score, for logs. *)
