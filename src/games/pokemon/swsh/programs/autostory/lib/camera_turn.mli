(** Sword and Shield: the right-stick press that turns the free camera, shared
    by a plan's [turn_camera] event and the walk at the Onix. *)

val press :
  x:float -> hold_ms:int -> (Wire.command, Engine_run.Failure.cause) result
(** The right stick held at [x] (-1 left to 1 right) for [hold_ms], then a 300
    ms settle. [Error] (cause [turn_camera]) when [x] is not a stick position.
*)
