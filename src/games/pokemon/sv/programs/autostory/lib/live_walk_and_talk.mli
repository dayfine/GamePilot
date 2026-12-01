(** {!Walk_and_talk} on the live effect handler: its screens read on the frame
    with the minimap's N and the map's templates uploaded. *)

val run :
  picture:Wire.box ->
  log:(string -> unit) ->
  Live_overworld.templates ->
  Walk_and_talk.route ->
  (unit, Engine_run.Failure.cause) result
(** Play the route with the game picture at [picture]. *)
