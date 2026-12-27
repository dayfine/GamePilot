(** {!Pick_starter} on the live effect handler: its screens read on the frame
    with the minimap's N and the map's templates uploaded. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  Sv_walk_live.Live_overworld.templates ->
  Pick_starter.starter ->
  (unit, Engine_run.Failure.cause) result
(** Play 01.03 with the game picture at [picture]. *)
