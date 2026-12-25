(** Whether the bag holds the ball a hunt's plan names, checked before the hunt
    starts: a shiny met with no such ball is caught with another, or left for a
    person. GamePilot's own (the fork throws by row and does not look). *)

val held :
  log:(string -> unit) -> string -> (bool, Pokemon_engine.Failure.cause) result
(** From the overworld and back: whether the Poké Balls pocket holds the ball.
*)

val require :
  held:(string -> (bool, Pokemon_engine.Failure.cause) result) ->
  string ->
  (unit, Pokemon_engine.Failure.cause) result
(** Fails as [no_ball], with no retry, when [held] says the ball is not there.
*)
