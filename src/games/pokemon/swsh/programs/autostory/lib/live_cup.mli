(** The Stow-on-Side Gym mission's teacup actions on the console: [spin_cup]
    ({!Cup_spin}, one fixed spin) and [ride_cup] ({!Cup_ride}, spins until X
    finds free control through {!Mash_control.control_free}, steered by
    {!Swsh_readers.Cup_lane} while it rides). *)

val actions :
  picture:Wire.box ->
  log:(string -> unit) ->
  Mash_control.game_steps ->
  (string
  * ('event -> Json_field.obj -> (unit, Engine_run.Failure.cause) result))
  list
(** [spin_cup] and [ride_cup], their stick batches sent through the daemon. *)
