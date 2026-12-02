(** Live wiring for {!Rescue_legendary}: subscribes dialog, overworld, Bag, and
    battle-menu probes and runs {!Rescue_legendary.run}. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** Run {!Rescue_legendary.run} on the live daemon. *)
