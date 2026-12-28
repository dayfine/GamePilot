(** Where the grass ahead ends: on open ground its far edge is the horizon, and
    a camera tilted until it lies mid-picture sees furthest. Ask only on open
    ground: a room's floor or a menu can read as grass. GamePilot's own. *)

val colours : Wire.Blob_find.filter
(** Area Zero's grass in sun and shade, as hue, saturation and value. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One narrow strip in each of 44 columns left of the player and between the
    player and the minimap. *)

val read : Effects.measurements -> float option
(** The row of the 1920x1080 frame where the grass that begins at the player's
    feet ends, 0 when it reaches the picture's top; [None] with less than a
    dozen columns of it, or without the probes. *)

val degrees_below : float -> float
(** This row, in degrees below the picture's middle; negative above it. *)
