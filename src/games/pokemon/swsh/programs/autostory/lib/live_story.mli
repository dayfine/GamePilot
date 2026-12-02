(** Live Switch wiring for SwSh AutoStory: subscribes to {!Swsh_readers} probes
    and drives {!Story_checkpoint} through {!Effects}. *)

val run :
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  ?save_end:bool ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Swsh_engine.Plan.t ->
  (unit, Story_checkpoint.failure) result
(** Runs one SwSh checkpoint on the live daemon using {!Swsh_readers}. *)
