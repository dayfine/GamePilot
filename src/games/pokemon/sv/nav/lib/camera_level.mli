(** How far to tilt the walking camera while the player runs, so that the
    horizon comes to about the middle of the picture, from where the grass ahead
    ends ([Grass_edge]). A little at a time, and nothing for a small error.
    Angles are degrees, tilts down positive; the grass's end is counted down
    from the picture's middle. GamePilot's own. *)

val step : edge_below:float -> tilted:float -> float
(** The tilt that brings the grass's end toward the middle: for open ground,
    where it is the horizon. [tilted] is what the sticks have tilted the camera
    since the picture. *)

val step_if_open :
  lost:bool -> edge_below:float -> tilt:float -> tilted:float -> float
(** {!step} only where the grass's end can be the horizon: about as far up as
    the camera, [tilt] down in the picture, looks down. A steep camera sees a
    slope of grass to the picture's top as well: that counts only when [lost],
    as no place is read there anyway. It never looks above the horizon. *)
