(** How far to tilt the walking camera while the player runs: so that the
    horizon comes to about the middle of the picture, or down to a tilt that is
    given. The horizon is taken from where the grass ahead ends
    ([Sv_readers.Grass_edge]), in degrees below the picture's middle, or on bare
    level ground from the camera's own tilt. A little at a time, and nothing for
    a small error. Degrees; a tilt down is positive. GamePilot's own. *)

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
(** {!step} where the grass's end can be the horizon, else 0; never up past
    level. It can be if it is at most 7 degrees below the horizon of a camera
    that looks down by [tilt] in the picture. On [Level] ground grass to the
    picture's top counts from any tilt. *)

val step_up_to_level : tilt:float -> float
(** The tilt that brings a camera that looks down by [tilt] toward level, where
    the horizon is mid-picture; never down. For level ground whose pictures show
    no end of grass. *)

val step_down_to : float -> tilt:float -> float
(** The tilt that brings a camera that looks down by [tilt] toward one that
    looks down so far, and never up. *)
