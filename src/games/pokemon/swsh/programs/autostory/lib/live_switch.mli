(** The [press_switch] game action on the console: {!Gym_switch.press} with the
    stick held through the daemon. *)

val action :
  Mash_control.game_steps ->
  'event ->
  Json_field.obj ->
  (unit, Engine_run.Failure.cause) result
(** Presses the switch in front of the player, stepping as the event's [sweep]
    says after a miss ({!Gym_switch.sweep_of_args}). *)
