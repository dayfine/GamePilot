(** Reader: the shiny star on the summary screen's first page (POKéMON INFO),
    left of the Pokémon's picture. Port of
    [PokemonFRLG/Inference/PokemonFRLG_ShinySymbolDetector.cpp]
    (https://github.com/PokemonAutomation/Arduino-Source): the same box
    (fractions of the game picture), the same color range, and its test: the
    pixels in range average more than 20 redder than blue. A box with no pixel
    in range reads not shiny, as the C++'s zero average does.

    Headroom: the star's red stands at least 125 above its blue on the Switch
    frames, 155 on mGBA frames with their colours shifted, against
    {!min_red_over_blue}; a frame without the star has no pixel in range. *)

val probes : Wire.probe_spec list

val star : Color_count.range
(** The star's yellow: (193, 152, 0) to (255, 255, 162). *)

val min_red_over_blue : float
(** 20: the C++'s [stats.average.b + 20 < stats.average.r]. *)

val shiny : Effects.measurements -> bool
(** On the summary's first page: the star shows. Read on another screen it means
    nothing. *)
