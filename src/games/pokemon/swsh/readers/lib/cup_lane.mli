(** Sword and Shield: whether the Stow-on-Side Gym mission's teacup rolls in its
    course's right lane, along the arena's outer wall (its top bend included).
    The camera follows the cup, so there the dark purple outside the arena fills
    the right of the screen; everywhere else that part shows the course's blue
    floor. *)

val probes : picture:Wire.box -> Wire.probe_spec list
(** Colour stats of one box right of the screen's centre. *)

val in_right_lane : Effects.measurements -> bool
(** The box is dark purple: red well above green, against its blue. *)
