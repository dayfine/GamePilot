(** Live Switch wiring for SwSh AutoStory: subscribes to {!Swsh_readers} probes
    and drives {!Story_checkpoint} through {!Effects}. *)

val run :
  ?on_event:(int -> string Engine_run.Event_progress.t -> unit) ->
  ?save_end:bool ->
  ?options:Run_options.t ->
  picture:Wire.box ->
  log:(string -> unit) ->
  Swsh_engine.Plan.t ->
  (unit, Story_checkpoint.failure) result
(** Runs one SwSh checkpoint on the live daemon using {!Swsh_readers}, applying
    [options] over any [new_game] event's plan args. *)

val enter_save :
  log:(string -> unit) -> picture:Wire.box -> (unit, string) result
(** Navigates SwSh's title screen after game launch into the overworld by
    pulsing A and confirming overworld control through
    {!Swsh_readers.Main_menu}. *)
