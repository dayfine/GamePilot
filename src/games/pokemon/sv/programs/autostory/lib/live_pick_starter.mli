(** {!Pick_starter} on the live effect handler: its screens read on the frame
    with the minimap's N and the map's templates uploaded. *)

type templates
(** The template PNGs: the minimap's N, the map's exit and rotate hint. *)

val read_templates : unit -> (templates, string) result
(** Read them from the repo. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  templates ->
  Pick_starter.starter ->
  (unit, Engine_run.Failure.cause) result
(** Play 01.03 with the game picture at [picture]. *)
