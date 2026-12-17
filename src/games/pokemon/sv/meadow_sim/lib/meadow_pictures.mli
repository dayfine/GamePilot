(** Where the walk to Area Zero's rock spot took its key frames, on the plane,
    for {!Meadow_keyframe}: worked out from what the plans say the good runs
    read against them, since the pictures' own poses were never measured.

    A steering waypoint ({!Sv_rules.Keyframe_steer}) was read over its window of
    the recording at scales from [high] down to [low]: its scene stands
    [span / (high - low)] s ahead ([span] the window's running), and its picture
    was taken where the scale is 1, [depth * (high - 1)] s into the window,
    facing the recording's camera less the heading wanted there. Its heading
    holds across the window, so the features it is read by stand far off (100
    s). It fits from the window's start to its end and 1.5 s beyond.

    The spot's pictures stand on the rock spot, the camera as the recording
    arrived: the near one read 21 degrees left at the spot (run 99.48-1) and
    shows a scene 5 s ahead, fitting within 4 s; the far one read 10 degrees
    right at a scale of 1.08 and shows the far arch 30 s ahead, fitting within
    12 s; the approach pictures were taken 1 s and 4 s before the spot. *)

type recording = {
  place : float -> Meadow_world.vec;
      (** where a clean walk of the recording is at its ms *)
  camera : float -> float;  (** and its camera's heading *)
}
(** A recording walked once with nothing in the way. *)

val of_steer :
  recording -> Sv_rules.Keyframe_steer.t -> Meadow_keyframe.picture list
(** The steering waypoints' pictures, a waypoint without a scale window taken as
    0.8 to 1.2. *)

val at_spot :
  spot:Meadow_world.vec -> heading:float -> Meadow_keyframe.picture list
(** The rock spot's pictures ([area-zero-rock-spot-ref-near.png],
    [-ref-far.png], [-approach-1s.png], [-approach-4s.png]), the camera's
    heading at the spot [heading]. *)

val rock_spot :
  recording ->
  Sv_rules.Keyframe_steer.t ->
  spot:Meadow_world.vec ->
  heading:float ->
  Meadow_keyframe.picture list
(** {!at_spot}'s, then {!of_steer}'s pictures the spot does not have. *)
