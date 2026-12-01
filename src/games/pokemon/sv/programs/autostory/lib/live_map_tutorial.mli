(** {!Map_tutorial} on the live effect handler: its screens read on the frame
    with the map's and the item card's templates uploaded. *)

type templates
(** The template PNGs: the map's exit and rotate hint, the white A button. *)

val read_templates : unit -> (templates, string) result
(** Read them from the repo. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  templates ->
  (unit, Engine_run.Failure.cause) result
(** Play 01.02-map-tutorial with the game picture at [picture]. *)
