(** {!Tutorial_save} on the live effect handler, on its own: the save a
    checkpoint makes at its passing end (the runner's [save_end]). The main menu
    reads open on its cursor or its highlight, as AutoStory's walks read it, so
    the save starts from the overworld or from the main menu a checkpoint may
    end with. It leaves the menu with {!Tutorial_save.run_to_overworld}: no B
    once the overworld shows. *)

val screen_of : Effects.measurements -> Tutorial_save.screen
(** What the save reads on one frame of its probes. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** Save with the game picture at [picture]. *)
