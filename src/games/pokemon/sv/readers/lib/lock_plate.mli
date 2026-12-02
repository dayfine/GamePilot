(** Reader: the overworld [ZL] lock-on level pill over a wild Pokémon, and
    whether the caught Poké Ball icon appears beside it.

    Measured on console A (Scarlet, 2026-12-02, uncaught and caught Fidough):
    - Level pill: dark charcoal rounded rectangle (~145-149 x 39 px at 1080p,
      RGB ~(61-73, 71-75, 74-84)) in the upper 75% of the frame.
    - Caught icon: red-and-white Poké Ball immediately to the right of the pill
      ([x + w + 4 .. x + w + 56], [y - 4 .. y + h + 4]). Uncaught shows 0.000
      red and 0.000 white; caught shows ~0.050 red and ~0.070 white.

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
