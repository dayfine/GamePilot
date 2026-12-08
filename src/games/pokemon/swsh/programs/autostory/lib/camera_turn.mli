(** Sword and Shield: the right-stick press that turns the free camera, and the
    turn that brings it back behind the player after a battle. *)

val press :
  x:float -> hold_ms:int -> (Wire.command, Engine_run.Failure.cause) result
(** The right stick held sideways at [x] (-1 left to 1 right) for [hold_ms],
    then a 300 ms settle. [Error] (cause [turn_camera]) when it is not a stick
    position. *)

val turn : deg:int -> (Wire.command, Engine_run.Failure.cause) result
(** The right stick held all the way right ([deg] > 0) or left long enough to
    turn the camera [|deg|] degrees, a full turn about 3.9 s, then the settle.
*)

val turn_in_control :
  Swsh_actions.Screen_walk.game_steps ->
  clear_battle:(unit -> (unit, Engine_run.Failure.cause) result) ->
  battles:int ->
  deg:int ->
  (unit, Engine_run.Failure.cause) result
(** A standing {!turn}, then a control check: a battle that took control (one
    starting as the walk before it ended) is cleared with [clear_battle] and the
    whole turn made again, at most [battles] times. The check is the walk's
    [confirm_control], a frame read where the Y-Comm icon shows. *)

type turn_back = {
  signed_deg : float;  (** the leg's heading as -180..180 *)
  x : float;  (** the right stick's x, held all the way: -1 or 1 *)
  hold_ms : int;  (** how long the stick is held *)
}
(** A camera turn back by a leg's heading; {!press} makes it. *)

val back_from_heading : float -> turn_back option
(** The turn that undoes a leg's heading (degrees clockwise from straight ahead)
    after a battle left the camera behind the player, or [None] for a leg
    straight ahead. A full turn is about 3.9 s of the stick held. *)
