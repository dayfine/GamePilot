(** A goal walk ({!Sv_walk.Goal_walk}) played in the simulated meadow by the
    real walk code: straights raced by the real dodge ({!Meadow_run}), the
    landmarks' bearings read from where they truly stand, a little off, when
    their picture would be in view. With the key frames placed
    ({!Meadow_keyframe}), the goal's approach runs as on the console
    ({!Sv_walk.Goal_approach}): the spot's pictures looked for, the camera
    turned, the walk in stopped by the key-frame gate; without, the walk ends at
    the goal as reckoned. *)

type landmark = {
  mark : Sv_rules.Goal_route.landmark;  (** as the plan gives it *)
  truth : Meadow_world.vec;  (** where it stands in this run's meadow *)
}
(** A landmark the walk may read. *)

val half_view_deg : float
(** A landmark's picture is found within this of the camera's heading. *)

val read_for_test :
  Meadow_world.t ->
  landmark list ->
  unit ->
  (Sv_rules.Goal_route.landmark * float) list
(** The landmarks in view now, each at its bearing right of the camera. *)

val play :
  Meadow_world.t ->
  avoid:bool ->
  ?pushed:bool ->
  ?pictures:Meadow_keyframe.picture list ->
  ?leg_spread_deg:float ->
  ?log:(Meadow_world.t * string -> unit) ->
  landmarks:landmark list ->
  Sv_rules.Goal_route.t ->
  Meadow_run.outcome
(** The goal walk in the world: a flee turns the camera at random and, with
    [pushed], moves the player 1 to 3 s ({!Meadow_push}); each straight runs
    [leg_spread_deg] off its heading at random; [log] gets each log line, the
    dodge's too, with the world then. *)

val leg_spread_deg : float
(** 2: the plane's angle spread, from the fits of its scale. *)
