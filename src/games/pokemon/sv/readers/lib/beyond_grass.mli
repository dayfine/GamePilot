(** What stands at the far edge of the grass, in 40 upright strips across the
    picture: dark rock, or a river, light and faintly blue; and grass past such
    ground. It gives a walk along a rock wall, down to a river or across one its
    direction. It goes by colour in Area Zero's light: any dark thing reads as
    rock, and pale cliffs, huts and violet wings as a river, so ask only where
    one of them is expected. GamePilot's own. *)

val rock_blue : Wire.Blob_find.filter
(** Dark blue rock: a wall in the shade, or a pale rock's cracks. *)

type t
(** One picture's strips. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** One [core.find@1] probe in each strip. *)

val read : Effects.measurements -> t option
(** [None] when a strip's probe is missing. *)

val rock_on_the_right : t -> float option
(** The left end of the rock at the picture's right edge, in degrees right of
    where the camera looks; [None] without rock there. A strip with no grass
    above the player's waist counts as rock (near rock, or a river). A Pokémon
    in front is looked past, but it, a boulder or shade can move the end. *)

val riverbed : t -> float option
(** The middle of the river along the grass, its water and its bed, in the same
    degrees. A boulder's sunlit face does not count, but its shaded side and a
    cliff seen over a tree may, and move the middle. [None] when under a tenth
    of the picture's width shows one, or no grass shows before it. *)

val grass_beyond : t -> float option
(** The middle of the widest patch of grass that has other ground before it, in
    the same degrees: the far bank to a player on a riverbed. A green tree,
    clifftop or friend's backpack there counts too. [None] when fewer than 3 of
    the 40 strips in a row show one. *)
