(** The live camera aim: a plan's [align_camera] on the Switch, its template
    read from SV's [assets/landmarks] (or its landmark read by an SV colour
    reader, {!Sv_walk.Reader_landmark}) and aimed with {!Switch.Landmark_aim} at
    SV's {!Sv_rules.camera_tap_rate}. As SwSh's [Live_camera]. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** Aim the camera at the plan's landmark. *)
