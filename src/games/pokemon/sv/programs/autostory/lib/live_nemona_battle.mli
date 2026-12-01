(** {!Nemona_battle} on the live effect handler: its screens read on the frame
    with the minimap's N and the map's templates uploaded. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  (unit, Engine_run.Failure.cause) result
(** Play 01.04 with the game picture at [picture]. *)
