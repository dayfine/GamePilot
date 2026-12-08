(** The stick press that holds one leg of a Sword and Shield walk. *)

val press :
  camera:(float * float) list ->
  leg_index:int ->
  degrees:float ->
  int ->
  (Wire.command, Engine_run.Failure.cause) result
(** The left stick toward [degrees] for the given milliseconds, with the right
    stick at the walk's [camera] (x, y) for leg [leg_index] when it is not
    centred, turning the camera as the player moves. [Error] (cause
    [walk_stick]) when a stick is out of range. *)
