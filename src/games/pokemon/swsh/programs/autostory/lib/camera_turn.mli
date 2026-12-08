(** Sword and Shield: the right-stick press that turns the free camera, shared
    by a plan's [turn_camera] event and the walk at the Onix. *)

val press :
  x:float ->
  y:float ->
  hold_ms:int ->
  (Wire.command, Engine_run.Failure.cause) result
(** The right stick held at ([x], [y]) (x -1 left to 1 right) for [hold_ms],
    then a 300 ms settle. [Error] (cause [turn_camera]) when it is not a stick
    position. *)

val back_from_heading :
  float -> (float * (Wire.command, Engine_run.Failure.cause) result) option
(** The press that turns the camera back by a leg's heading (degrees clockwise
    from straight ahead) after a battle left the camera behind the player: the
    heading as -180..180 and the press, or [None] for a leg straight ahead. A
    full turn is about 3.9 s of the stick held all the way. *)
