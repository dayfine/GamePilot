(** How far to tilt the walking camera while the player runs, so that the
    horizon comes to about the middle of the picture. The horizon is taken from
    where the grass ahead ends ([Grass_edge]), in degrees below the picture's
    middle. A little at a time, and nothing for a small error. Degrees; a tilt
    down is positive. GamePilot's own. *)

val step : edge_below:float -> tilted:float -> float
(** The tilt that brings the grass's end toward the middle: for open ground,
    where it is the horizon. [tilted] is what the sticks have tilted the camera
    since the picture. *)

(** What is known of the ground ahead. *)
type ground =
  | Level  (** no slope: grass to the picture's top runs on to the horizon *)
  | May_slope  (** a slope, too, can fill the picture to its top with grass *)

val step_if_horizon :
  ground -> edge_below:float -> tilt:float -> tilted:float -> float
(** {!step} where the grass's end can be the horizon, else 0: about as far up as
    the camera looks down in the picture, [tilt]. Grass to the picture's top
    counts when the ground is [Level] or the camera hardly looks down; it is
    then never tilted up past level. *)
