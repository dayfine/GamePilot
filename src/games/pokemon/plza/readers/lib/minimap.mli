(** Reader: which recorded minimap the top-left minimap shows, as the fork pins
    a checkpoint's start (Inference/Map/PokemonLZA_MinimapMatch.cpp): the
    minimap's cells, a ring of them gain-matched to each reference and compared
    by RMS; the nearest reference within 30 is the reading
    ({!Minimap_references}).

    Where it differs: the fork averages each cell over the frame it is given;
    the daemon gives each cell's mean on the 1080p frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** A [core.color_stats@1] probe per ring cell, for a game picture at [picture]
    in the frame. *)

val reference_names : string list
(** The references that parsed: all of {!Minimap_references.all}. *)

val distances : Effects.measurements -> (string * float) list option
(** Each reference's distance from the ring; [None] when a probe is missing. *)

val read : Effects.measurements -> string option
(** The nearest reference within 30; [None] when none is, or a probe is missing.
*)
