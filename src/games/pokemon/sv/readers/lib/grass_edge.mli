(** Where the grass ahead ends: on open ground its far edge is the horizon, and
    a camera tilted until it lies mid-picture sees furthest. Ask only on open
    ground: a room's floor or a menu can read as grass. GamePilot's own. *)

val grass_colours : Wire.Blob_find.filter
(** Hue, saturation and value of grass in the sun and in shade; light-green
    leaves are in it too. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One narrow strip in each of 44 columns left of the player and between the
    player and the minimap. *)

val read : Effects.measurements -> float option
(** The row of the 1920x1080 frame where the grass that begins at the player's
    feet ends, 0 when it reaches the picture's top; [None] with less than a
    dozen columns of it, or without the probes. *)

type line = (float * float) list
(** Where the grass ends column by column: points (x, y) of the 1920x1080 frame,
    x ascending; straight between two points, level beyond the ends. *)

val line_probes : picture:Wire.box -> Wire.probe_spec list
(** {!probes} and more strips behind the player, for {!line}. *)

val line : Effects.measurements -> line option
(** The grass's edge from the picture's left to the minimap; [None] where
    {!read} is. A light-green tree at the lawn's end reads as grass: the line
    goes over it. Where a body hides the grass, the line drops to the grass
    under it, by 380 pixels or so behind a player close to the camera. *)

val row_at : line -> float -> float option
(** The line's row in this column; [None] for a line of no points. *)

val begins_at :
  Effects.measurements ->
  within:float ->
  from:float ->
  upto:float ->
  float ->
  bool
(** Whether grass begins this near the row, above or below, in every strip of
    {!probes} between the two columns, joined to the player's feet or not: at a
    rock close to the player {!line} ends, and grass goes on past it. [false]
    with no such strip there, as behind the player. *)

val degrees_below : float -> float
(** This row, in degrees below the picture's middle; negative above it. *)
