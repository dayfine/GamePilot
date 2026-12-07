(** The gym mission's game actions on the console: [press_switch]
    ({!Gym_switch.press}, the stick held through the daemon) and [open_door] (A
    on the door in front, then mash to free control). *)

val actions :
  Mash_control.game_steps ->
  (string
  * ('event -> Json_field.obj -> (unit, Engine_run.Failure.cause) result))
  list
(** [press_switch] presses the switch in front of the player, stepping as the
    event's [sweep] says after a miss ({!Gym_switch.sweep_of_args}). [open_door]
    is a talk that waits longer for the door's scene. *)
