(** Reader: the name plate over a locked-on wild Pokémon, and whether it shows
    the caught mark. Ported from PokemonLZA_CaughtMarkReader.cpp: its plate bar
    (the widest flat green blob in the upper frame) and caught mark (a Poke Ball
    in a box beside the bar) reads.

    Where it differs: the fork counts the box's pinkish red and white pixels,
    which the female mark (a pinkish red disc round a white sign) also has; here
    the ball is told by its shape. The mark takes two frames: the bar
    ({!probes}), then the mark's probe placed from it ({!mark_probes}). *)

type bar = { x : float; y : float; w : float; h : float }
(** The bar's box, in pixels of the 1080p frame. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** The bar's [core.find@1] probe. *)

val bar : Effects.measurements -> bar option
(** The widest flat bar; [None] with no plate. *)

val centre : bar -> float * float
(** The bar's centre, as fractions of the frame (the fork's target x and y). *)

val mark_probes : picture:Wire.box -> bar -> Wire.probe_spec list
(** The caught mark's probe over its box above this bar: its red and white
    blobs. *)

val caught : Effects.measurements -> bar -> bool option
(** Whether {!mark_probes}' result for this bar shows the ball: [false] when the
    mark's box is off the frame (no pixels to count, as the fork's); [None] when
    the result is missing. *)
