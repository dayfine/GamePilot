(** Reader: the two badges on HOME's box screen (the left pane,
    {!Box_view.Home_box}) that keep a Pokémon out of the connected game, both at
    the top right of a slot's icon: the no-entry mark (a pink circle with a
    slash) and a purple shield with a Poké Ball, which HOME draws instead of the
    mark on some Pokémon the game refuses. Both match their badge's shape, so
    red, pink or purple Pokémon do not read as marked. *)

val probes :
  mark:Effects.template_hash ->
  shield:Effects.template_hash ->
  Wire.probe_spec list
(** Two probes per slot of HOME's box, one per badge's template. *)

val no_entry : Effects.measurements -> Box_view.slot -> bool
(** The slot shows either badge ({!marked} or {!shielded}): the Pokémon cannot
    enter the game. A slot of the game's box never reads so. *)

val marked : Effects.measurements -> Box_view.slot -> bool
(** The slot shows the no-entry mark: its probe scores {!max_score} or less. *)

val shielded : Effects.measurements -> Box_view.slot -> bool
(** The slot shows the shield: its probe scores {!max_shield_score} or less. *)

val max_score : float
(** 0.12. *)

val max_shield_score : float
(** 0.02. *)

val score : Effects.measurements -> Box_view.slot -> float option
(** The mark's probe score, for logs. *)

val shield_score : Effects.measurements -> Box_view.slot -> float option
(** The shield's probe score, for logs. *)
