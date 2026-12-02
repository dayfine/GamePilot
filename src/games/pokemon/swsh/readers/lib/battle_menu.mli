(** Sword and Shield's battle command menu: the four pills (Fight, Pokémon, Bag,
    Run) on the bottom right, where the selected pill is solid black and the
    other three are solid white. *)

val slots : int
(** Number of battle command pills (4: Fight=0, Pokémon=1, Bag=2, Run=3). *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour-stats probes on the quiet upper strip of each of the four pills. *)

val selected_slot : Effects.measurements -> int option
(** Selected pill index (0..3) when exactly one pill is solid black and the
    other three are solid white; [None] otherwise. *)

val shown : Effects.measurements -> bool
(** [true] when the battle command menu is on screen. *)
