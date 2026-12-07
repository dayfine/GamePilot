(** Reader: the shiny star on the summary screen's first page (POKéMON INFO),
    left of the Pokémon's picture. Port of
    [PokemonFRLG/Inference/PokemonFRLG_ShinySymbolDetector.cpp]: the same box,
    colour range and test. A box with no pixel in range reads not shiny, as the
    C++'s zero average does. Headroom: the star's red stands at least 125 above
    its blue against {!min_red_over_blue}; no star, no pixel in range. *)

val probes : Wire.probe_spec list

val star : Color_count.range
(** The star's yellow: (193, 152, 0) to (255, 255, 162). *)

val min_red_over_blue : float
(** 20: the C++'s [stats.average.b + 20 < stats.average.r]. *)

val shiny : Effects.measurements -> bool
(** On the summary's first page: the star shows. Read on another screen it means
    nothing. *)
