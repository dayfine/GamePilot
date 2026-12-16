(** A plan's key-frame gate ({!Sv_rules.Keyframe_gate}): a walk's
    ["end": "keyframe"] with its ["keyframe"] object, and a ["keyframe_pose"]
    step's args. Each reference is
    [{"image": "x.png", "min_inliers": 40, "scale": [lo, hi], "yaw_deg": [lo,
     hi]}], the windows optional. *)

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
