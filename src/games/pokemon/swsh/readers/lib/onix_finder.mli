(** Where the Onix that wanders past the Meetup Spot's fence in the Wild Area
    stands on screen, from the note's spot where 03.02 saves. Seen from there it
    is a light grey chain of rocks against dark trees and green grass, so the
    largest blob of mid grey ([core.find@1], every channel 110 to 160) in the
    band below the far hills is the Onix (measured on console B, 2026-12-06).
    Elsewhere (in front of the red cliffs, in shade) this does not hold. New
    code, no fork counterpart. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The [core.find@1] probe over the band [y = 0.25 .. 0.90]. *)

val center_x : Effects.measurements -> float option
(** The centre of the Onix's box, as a fraction of the picture's width, or
    [None] when no blob is big enough. *)
