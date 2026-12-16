(** Point the left stick toward a compass heading relative to the camera's
    heading, falling back to turning the camera when the minimap's N does not
    read. Shared by {!Map_walk} and {!Steady_ride}. *)

val stick_deg : camera:float -> heading:float -> float
(** Compass [heading] as degrees clockwise off [camera], 0 to under 360. *)

val hold_toward :
  read_camera_heading:(unit -> float option) ->
  face:(heading_deg:float -> (unit, Engine_run.Failure.cause) result) ->
  hold:(stick_deg:float -> hold_ms:int -> int) ->
  log:(string -> unit) ->
  heading:float ->
  hold_ms:int ->
  (int, Engine_run.Failure.cause) result
(** Hold for [hold_ms] toward compass [heading]: when [read_camera_heading]
    reads the camera's heading, holds at {!stick_deg} without turning; otherwise
    calls [face ~heading_deg:heading] and holds straight ahead
    ([stick_deg = 0.]). *)
