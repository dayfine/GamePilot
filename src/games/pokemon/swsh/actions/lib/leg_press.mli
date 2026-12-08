(** The stick press that holds one leg of a Sword and Shield walk. *)

val press :
  degrees:float -> int -> (Wire.command, Engine_run.Failure.cause) result
(** The left stick toward [degrees] for the given milliseconds. [Error] (cause
    [walk_stick]) when the stick is out of range. *)
