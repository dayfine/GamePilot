(** Olive Roll green-blob detector, ported from
    [VideoGames/PokemonSV/Inference/Overworld/PokemonSV_OliveDetector.cpp] in
    the fork.

    Instead of the fork's green-gap filter and template matcher, this uses
    [core.find@1] with four overlapping green RGB bands (keeping blue <= 75 to
    exclude teal ramp camo and fence posts) covering night, dusk, midday, and
    bright-sun lighting, and picks the largest blob passing aspect-ratio and
    fill bounds. *)

type box = { x : float; y : float; w : float; h : float }
(** The olive's bounding box in normalised [0..1] screen fractions. *)

val center : box -> float * float
(** [(cx, cy)] of [box] in normalised [0..1] screen fractions. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the middle band ([y = 0.30..0.70]) where the
    fork searches for the olive. *)

val read : Effects.measurements -> box option
(** The largest green olive blob found in the current frame, or [None]. *)
