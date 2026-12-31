(** Reader: a tutorial card (the auto-heal tutorial after the starter, and later
    ones), ported from PokemonSV_TutorialDetector.cpp: the card's cream edge,
    about (255, 255, 235), solid along its bottom (0.235, 0.87, 0.10, 0.035 of
    the frame) and its left side (0.230, 0.18, 0.02, 0.72), as
    CommonTools/Images/SolidColorTest.cpp (channel shares within 0.15 of (0.342,
    0.342, 0.315)) and each mean summing to more than 500. Unlike the fork,
    which allows stddevs summing to 120, 40 at most: bright grass passed; and
    red at least 8 above blue: a white Pokémon close to the camera passed. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The two edges' colours. *)

val shown : Effects.measurements -> bool
(** Both edges cream. *)
