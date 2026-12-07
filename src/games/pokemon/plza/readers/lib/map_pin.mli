(** Reader: the player's pin on the full map (+ opens it), in the map's
    coordinates (the frame scaled to 800 x 450). Ported from
    PokemonLZA_MapPinReader.cpp: the largest blob of the arrow's blue in Wild
    Zone 1's window on the map.

    Where it differs: the fork takes the blob's centre of gravity, which
    [core.find@1] does not give; this takes its box's centre, a pixel or two of
    the map's off. *)

type point = { x : float; y : float }
(** Map coordinates: the frame scaled to 800 x 450. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probe, for a game picture at [picture] in the frame. *)

val read : Effects.measurements -> point option
(** The pin, or [None] when no blob is big enough or the probe is missing. *)
