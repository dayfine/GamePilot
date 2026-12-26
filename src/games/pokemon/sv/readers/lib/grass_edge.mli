(** Where the grass ahead ends: on open ground its far edge is the horizon, and
    a camera tilted until it lies mid-picture sees furthest. GamePilot's own. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One narrow strip in each of 44 columns left of the player and between the
    player and the minimap. *)

val read : Effects.measurements -> float option
(** The row of the 1920x1080 frame where the grass that begins at the player's
    feet ends, 0 when it reaches the picture's top; [None] with less than a
    dozen columns of it, or without the probes. *)

val degrees_below : float -> float
(** This row, in degrees below the picture's middle; negative above it. *)

val degrees_off : float -> float
(** So many pixels of the 1920x1080 frame from its middle, in degrees. *)

val grass : least_value:int -> Wire.Blob_find.filter
(** The grass's colours as hue, saturation and value, at least so bright. *)
