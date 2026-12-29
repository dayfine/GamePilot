(** How much of the ground a few steps ahead is grass, in any direction the
    picture shows: a band of 20 boxes across it at the player's shoulders, where
    the ground lies some way in front of them. It tells a slope or a lawn from
    bare rock and gravel. Rock beyond a drop fills the band too when the camera
    looks steeply down, so ask in more than one direction. A dark cave's wall
    can read as grass. GamePilot's own. *)

type t
(** One picture's shares. *)

val least_area : float
(** The pixels of the smallest patch of a colour that is no noise. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.find@1] probe in each box. *)

val read : Effects.measurements -> t option
(** [None] when a box's probe is missing. *)

val toward : t -> float -> float option
(** The share of grass, 0 to 1, this many degrees right of where the camera
    looks (left is negative), over about a sixth of the picture's width. [None]
    when less than half of that is in the picture. *)
