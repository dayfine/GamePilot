(** Reader: the tutorial's controls hint (the "?" card above "(L) Move") shows,
    so the player has control (the screen's [controls_hint] reading): the card
    sky blue ({!Pixel_shares.sky_blue}), its "?" and the strips around it not.
    Ported from PokemonLZA_ControlsHintDetector.cpp.

    Where it differs: the "?" may be 90% sky blue, not 70%, for a frame a tenth
    brighter. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!shown} needs, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** The card shows at some height. [false] when a probe is missing. *)
