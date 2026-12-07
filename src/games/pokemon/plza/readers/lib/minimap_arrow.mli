(** Reader: the bearing the player faces, clockwise from up, from the cyan arrow
    at the minimap's centre: away from the notch at the arrow's back. Ported
    from PokemonLZA_DirectionArrowDetector.cpp, which the fork's
    facing-direction read (PokemonLZA_BasicNavigation.cpp) uses.

    Where it differs: the daemon has no HSV probe, so the cyan is written as
    linear tests over [core.line_shares@1] rows, which disagree with OpenCV's
    range on 2% of its cyans, at its edges. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes, for a game picture at [picture] in the frame: one per row of the
    box. *)

val mask_of_rows : bool array array -> float option
(** The bearing from a mask (rows top to bottom, each a row of the box), as
    {!read} computes it; for tests. *)

val read : Effects.measurements -> float option
(** The bearing, in degrees, 0 to under 360; [None] when no arrow reads or a
    probe is missing. *)
