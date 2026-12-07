(** Sword and Shield's Y-Comm icon, the white tile with a blue wireless glyph in
    the bottom-left corner. The game draws it only while the player walks freely
    outside a Gym mission, so seeing it proves free control without pressing a
    button; its absence proves nothing (Gym missions hide it). A wild battle's
    opening flash may still show it for a moment. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour stats of two white corners of the tile and of the glyph's stem. *)

val shown : Effects.measurements -> bool
(** The tile's two corners are solid white and the stem is blue. *)
