(** Where a hold should have taken the player, for a walk whose read missed
    after it ({!Map_walk}). *)

val limit : int
(** Dead-reckoned spots in a row before a walk takes no position (2). *)

val hold_px : Stick_walk.Move_physics.t -> hold_ms:int -> float
(** The distance a hold of [hold_ms] covers at [physics]'s speed. *)

val reckon :
  Stick_walk.Move_physics.t ->
  Stick_walk.Map_leg.point ->
  heading:float ->
  hold_ms:int ->
  Stick_walk.Map_leg.point
(** [reckon physics from ~heading ~hold_ms] is [from] moved {!hold_px} along
    [heading] (degrees clockwise from north). *)
