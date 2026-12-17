(** A goal walk ({!Sv_walk.Goal_walk}) played in the simulated meadow by the
    real walk code: straights raced by the real dodge ({!Meadow_run}), the
    landmarks' bearings read, a little off, when their picture would match by
    its {!sight}. With the key frames placed ({!Meadow_keyframe}), the goal's
    approach runs as on the console ({!Sv_walk.Goal_approach}): the spot's
    pictures looked for, the camera turned, the walk in stopped by the key-frame
    gate; without, the walk ends at the goal as reckoned. *)

type sight = {
  min_range : float;  (** s: nearer, the picture does not match *)
  max_range : float;  (** s: farther off, the picture does not match *)
  half_view_deg : float;  (** and beyond this off the camera's heading *)
  hit_rate : float;  (** the share of frames within both that match *)
  false_rate : float;
      (** the share of the other frames that match anyway (dev/sv/perception.py:
          out of view, or a degenerate fit of scale 0) *)
  false_deg : float option;
      (** where a false match reads the landmark, right of the camera; [None]:
          anywhere in view *)
  range_rel_sd : float;
      (** relative standard deviation of scale-derived range *)
}
(** How a landmark's picture matches on the console's frames. *)

val half_view_deg : float
(** Half the camera's view, degrees. *)

val any_range : sight
(** Seen at any range within {!half_view_deg}, nine looks in ten, never falsely:
    the simulator's model before the console's frames were measured. *)

type landmark = {
  mark : Sv_rules.Goal_route.landmark;  (** as the plan gives it *)
  truth : Meadow_world.vec;  (** where it stands in this run's meadow *)
  sight : sight;  (** how its picture matches *)
}
(** A landmark the walk may read. *)

val read_for_test :
  Meadow_world.t -> landmark list -> unit -> Sv_walk.Landmark_fix.sighting list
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
