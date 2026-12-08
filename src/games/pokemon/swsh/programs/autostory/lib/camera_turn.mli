(** Sword and Shield: the right-stick press that turns the free camera, and the
    turn that brings it back behind the player after a battle. *)

val press :
  x:float ->
  y:float ->
  hold_ms:int ->
  (Wire.command, Engine_run.Failure.cause) result
(** The right stick held at ([x], [y]) (x -1 left to 1 right, y -1 down to 1 up)
    for [hold_ms], then a 300 ms settle. [Error] (cause [turn_camera]) when it
    is not a stick position. *)

val turn : deg:int -> (Wire.command, Engine_run.Failure.cause) result
(** The right stick held all the way right ([deg] > 0) or left long enough to
    turn the camera [|deg|] degrees, a full turn about 3.9 s, then the settle.
*)

type turn_back = {
  signed_deg : float;  (** the leg's heading as -180..180 *)
  x : float;  (** the right stick's x, held all the way: -1 or 1 *)
  hold_ms : int;  (** how long the stick is held *)
}
(** A camera turn back by a leg's heading; {!press} with [y = 0.] makes it. *)

val back_from_heading : float -> turn_back option
(** The turn that undoes a leg's heading (degrees clockwise from straight ahead)
    after a battle left the camera behind the player, or [None] for a leg
    straight ahead. A full turn is about 3.9 s of the stick held. *)
