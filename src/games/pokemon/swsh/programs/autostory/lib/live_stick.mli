(** One stick tilt on the console: {!Switch.Stick_tilt.tilt} submitted through
    the daemon, shared by the taxi's cursor nudges, the story's faces and the
    gym's switch presses. *)

val tilt :
  code:string ->
  release_ms:int ->
  float ->
  int ->
  (unit, Engine_run.Failure.cause) result
(** [tilt ~code ~release_ms heading hold_ms] holds the stick at [heading]
    degrees for [hold_ms], then waits [release_ms]. A tilt the Switch cannot
    make fails with [code]. *)
