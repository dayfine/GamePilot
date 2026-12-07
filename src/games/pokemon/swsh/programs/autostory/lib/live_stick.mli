(** One stick tilt on the console: {!Switch.Stick_tilt.tilt} submitted through
    the daemon, its error turned into the caller's failure. *)

val tilt :
  code:string ->
  release_ms:int ->
  float ->
  int ->
  (unit, Engine_run.Failure.cause) result
(** [tilt ~code ~release_ms heading hold_ms] holds the stick at [heading]
    degrees for [hold_ms], then waits [release_ms]. A tilt the Switch cannot
    make fails with [code]. *)
