(** The failures a map walk ({!Map_walk}) ends with. *)

val off_target :
  name:string ->
  Stick_walk.Map_leg.waypoint ->
  Stick_walk.Map_leg.point option ->
  Engine_run.Failure.cause
(** [leg_off_target]: still off the waypoint after its corrections. *)

val pin_lost :
  name:string -> Stick_walk.Map_leg.waypoint -> Engine_run.Failure.cause
(** [map_pin_not_read]: no position read on the way to the waypoint. *)

val interrupted :
  name:string ->
  Stick_walk.Map_leg.waypoint ->
  resumes:int ->
  Engine_run.Failure.cause
(** [leg_interrupted]: battles or calls restarted the waypoint [resumes] times.
*)
