(** Reader: the overworld party bar shows at the bottom left, so the player can
    move (the fork's can-move event). Ported from
    PokemonLZA_PartyBarDetector.cpp, its empty-last-slot check: the sixth slot's
    empty frame is a light line round a darkened inside. The bar also shows when
    its D-pad marker does ({!Party_marker}), as the fork's detector takes
    either. The filled slots are counted by {!Party_slots}. *)

val probes : picture:Wire.box -> assets:Blob_assets.t -> Wire.probe_spec list
(** The probes {!shown} needs, for a game picture at [picture] in the frame. *)

type margin = { inside : float; outside : float }
(** One edge: how much brighter its line is than the strip inside and the one
    outside. *)

val margins : Effects.measurements -> margin list option
(** The four edges' margins (top, bottom, left, right); [None] when a probe is
    missing. *)

val last_slot_empty : Effects.measurements -> bool
(** Every edge clears its margins: the last slot's empty frame shows. [false]
    when a probe is missing. *)

val shown : Effects.measurements -> bool
(** The bar shows: its D-pad marker, or its last slot empty. *)
