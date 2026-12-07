(** Reader: the overworld [ZL] lock-on level pill over a wild Pokémon, and
    whether the caught Poké Ball icon appears beside it.

    The level pill is a dark charcoal rounded rectangle (about 147 x 39 px at
    1080p, about (67, 73, 79)) in the upper 75% of the frame. The caught icon, a
    red-and-white Poké Ball, sits just right of the pill: about 5% red and 7%
    white of its box when caught, none when not.

    Because the caught-icon box follows the pill's screen position, reading the
    caught state takes two frames: find the pill with {!probes} on one frame,
    then subscribe {!mark_probes} on the next. *)

type pill = { x : float; y : float; w : float; h : float }
(** The level pill's bounding box in pixels of the 1920x1080 frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The level pill's [core.find@1] probe over the upper 75% of the frame. *)

val pill : Effects.measurements -> pill option
(** The detected level pill closest to the horizontal centre of the frame, or
    [None] when no wild Pokémon is locked on. *)

val mark_probes : picture:Wire.box -> pill -> Wire.probe_spec list
(** Red and white [core.color_count@1] probes over the caught-icon box beside
    this pill. Empty when the box falls outside the frame. *)

val caught : Effects.measurements -> bool option
(** [Some true] when {!mark_probes} show both the red and white halves of the
    caught Poké Ball icon; [Some false] when measured and absent; [None] when
    either measurement is missing. *)
