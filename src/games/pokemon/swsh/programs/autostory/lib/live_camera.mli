(** The live camera aim: a plan's [align_camera] on the Switch, its landmark's
    template uploaded and matched while {!Swsh_actions.Camera_align} taps the
    right stick. *)

val align :
  picture:Wire.box ->
  log:(string -> unit) ->
  string ->
  (unit, Engine_run.Failure.cause) result
(** Aim the camera at the named landmark ({!Swsh_readers.Camera_landmark}). *)
