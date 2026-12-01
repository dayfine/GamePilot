(** {!Tutorial_save} on the live effect handler, on its own: the save a
    checkpoint makes at its passing end (the runner's [save_end]). The main menu
    reads open on its cursor or its highlight, as {!Live_walk_and_talk} reads
    it, so the save starts from the overworld or from the main menu that a
    checkpoint ends with (01.03 to 01.05). *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  unit ->
  (unit, Engine_run.Failure.cause) result
(** Save with the game picture at [picture]. *)
