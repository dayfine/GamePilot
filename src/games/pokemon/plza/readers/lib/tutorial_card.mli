(** Reader: a modal tutorial card shows; only A turns its pages (the screen's
    tutorial card reading). Ported from PokemonLZA_TutorialCardDetector.cpp: the
    card's panel bright, both edges beside it dark and flat.

    Where it differs: the panel needs 200 a channel, not 225, which a card a
    tenth dimmer (216) misses. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The probes {!shown} needs, for a game picture at [picture] in the frame. *)

val shown : Effects.measurements -> bool
(** A card shows. [false] when a probe is missing. *)
