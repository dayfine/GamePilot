(** The [fly_taxi] game action on the console: {!Swsh_actions.Flying_taxi} with
    the live X menu, button presses, stick nudges and a mash until the
    overworld. *)

val action :
  log:(string -> unit) ->
  Menu_control.game_steps ->
  Mash_control.game_steps ->
  'context ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** Reads the event's [from] and [to], places
    {!Swsh_actions.Flying_taxi.known_places} has, and calls the taxi from one to
    the other. *)
