(** Reader: the capture card's no-signal picture, the colour bars it shows when
    no HDMI signal reaches it (the console asleep, off or undocked, the cable
    out). New here, no fork code. Console A's card (2026-11-29, issue #417)
    shows eight equal vertical bands, each one flat colour: white, yellow, cyan,
    green, magenta, red, blue, black. A probe a band, inset from its edges (a
    strip of the frame, clipped to the game picture, so the GBA app's viewport
    reads it too); the bars are shown when every strip is solid and each channel
    is on (bright) or off (dark) as its band's colour says. No game or Switch
    screen paints eight flat bands in that order. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The strips' [color_stats] probes, for a game picture at [picture] in the
    frame (the [hello]'s viewport). *)

type margins = { weakest_on : float; strongest_off : float; noisiest : float }
(** How the strips read against the bars' colours: the dimmest channel that
    should be on, the brightest that should be off, and the largest stddev sum
    of a strip, each 0 to 255 (the stddev sum 0 to 765). *)

val margins : Effects.measurements -> margins option
(** [None] when a strip's probe is missing. *)

val on_min : float
(** 160: the least an on channel reads. *)

val off_max : float
(** 96: the most an off channel reads. *)

val max_stddev_sum : float
(** {!Solid_color.solid_max_stddev}: the most a strip's channel stddevs add up
    to. *)

val shown : Effects.measurements -> bool
(** The card's colour bars: every strip within {!on_min}, {!off_max} and
    {!max_stddev_sum}. [false] when a probe is missing. *)

val message : string
(** What to tell the person at the console when {!shown}. *)
