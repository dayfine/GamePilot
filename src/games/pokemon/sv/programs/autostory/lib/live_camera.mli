(** The live camera aim: a plan's [align_camera] on the Switch, its template
    read from SV's [assets/landmarks] and aimed with {!Switch.Landmark_aim} at
    SV's {!Sv_rules.camera_tap_rate}. As SwSh's [Live_camera]. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** Aim the camera at the plan's landmark. *)

val absent :
  picture:Wire.box ->
  log:(string -> unit) ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** Pass only when the plan's landmark is not seen. *)
