(** Reader: a tutorial card (the auto-heal tutorial after the starter, and later
    ones), ported from PokemonSV_TutorialDetector.cpp: the card's cream edge,
    about (255, 255, 235), solid along its bottom (0.235, 0.87, 0.10, 0.035 of
    the frame) and its left side (0.230, 0.18, 0.02, 0.72), as
    CommonTools/Images/SolidColorTest.cpp with its default limits (channel
    shares within 0.15 of (0.342, 0.342, 0.315), stddevs summing to 120 at most)
    and each mean summing to more than 500. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two edges' colours. *)

val shown : Effects.measurements -> bool
(** Both edges cream. *)
