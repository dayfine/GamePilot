(** A plan's key-frame gate ({!Sv_rules.Keyframe_gate}): a walk's
    ["end": "keyframe"] with its ["keyframe"] object, and a ["keyframe_pose"]
    step's args. Each reference is
    [{"image": "x.png", "min_inliers": 40, "scale": [lo, hi], "yaw_deg": [lo,
     hi]}], the windows optional. *)

val reference :
  where:string ->
  Json_field.obj ->
  (Sv_rules.Keyframe_gate.reference, string) result
(** One reference: [image], [min_inliers], optional [scale] and [yaw_deg]
    windows; unknown fields refused. *)

val gate :
  where:string ->
  default_frames:int ->
  Json_field.obj ->
  (Sv_rules.Keyframe_gate.t, string) result
(** [{"references": [...], "frames": n}]; [frames] defaults to [default_frames].
    Unknown fields, no reference, a missing image or [min_inliers] and a bad
    window are refused. *)

val pose : where:string -> Json_field.obj -> (Sv_rules.Action.t, string) result
(** A ["keyframe_pose"] step: its gate, [frames] 1 by default. *)

val walk_keyframe :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  (Sv_rules.Keyframe_gate.t option, string) result
(** A walk's gate: [Some] with ["end": "keyframe"], whose ["keyframe"] object (2
    frames by default) it needs, on ["timed_sticks"] with
    ["wild": "flee_and_go"]; a ["keyframe"] object without that end is refused.
*)

val walk_steer :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  gate:Sv_rules.Keyframe_gate.t option ->
  (Sv_rules.Keyframe_steer.t option, string) result
(** A walk's ["keyframe_steer"] on ["timed_sticks"] with
    ["wild": "flee_and_go"]: waypoints of image, min_inliers, scale, from_ms,
    until_ms, heading_deg [a, b], tolerance_deg and hold_until_next; reaim. With
    the key-frame [gate], 8 pictures at most. *)

val walk :
  where:string ->
  Json_field.obj ->
  wild:Sv_rules.Walk_args.wild ->
  Sv_rules.Walk_args.path ->
  ( Sv_rules.Keyframe_gate.t option * Sv_rules.Keyframe_steer.t option,
    string )
  result
(** {!walk_keyframe} and {!walk_steer} together. *)
