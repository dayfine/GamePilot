(** A hold that a rock, ledge or cliff stopped: the walk steps aside before its
    next correction, since our maps do not show boulders and a correction toward
    the waypoint would push into the same rock again. *)

type game_steps = {
  face : heading_deg:float -> (unit, Engine_run.Failure.cause) result;
      (** Turn the camera to a compass heading in degrees clockwise from north.
      *)
  walk_forward : hold_ms:int -> unit;  (** Hold the left stick forward. *)
  log : string -> unit;  (** Log a progress line. *)
}
(** What a sidestep reads and does in the game. *)

val stuck : moved_px:float -> hold_px:float -> bool
(** [stuck ~moved_px ~hold_px] when a hold meant to go [hold_px] (8 px or more)
    went under a quarter of it. *)

val heading : heading:float -> correction:int -> float
(** The sidestep's heading: 50 degrees left of [heading] on an even [correction]
    (the first walk is 0), right on an odd one. *)

val step :
  game_steps ->
  heading:float ->
  correction:int ->
  (unit, Engine_run.Failure.cause) result
(** Turns to {!heading} and holds {!hold_ms}. *)

val hold_ms : int
(** A sidestep's hold (700 ms). *)

val heading_to : Stick_walk.Map_leg.point -> Stick_walk.Map_leg.point -> float
(** The compass heading from one map point to another. *)
