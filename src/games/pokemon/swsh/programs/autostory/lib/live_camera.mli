(** The live camera aim: a plan's [align_camera] on the Switch, its template
    read from SwSh's assets and aimed with {!Switch.Landmark_aim} at SwSh's
    {!Swsh_rules.camera_tap_rate}. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** Aim the camera at the plan's landmark. *)
