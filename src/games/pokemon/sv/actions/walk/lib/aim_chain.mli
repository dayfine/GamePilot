(** A run of aim points ridden in one hold ({!Steered_route}): the camera
    faces the first leg once, and each leg after it is the left stick at that
    leg's heading off the camera's, so the ride never stops between points. SV's
    camera stays put while the ride goes sideways to it (Alfornada Cavern,
    2026-12-12). The stick is queued in short chunks, one ahead, as
    {!Steer_ride} queues its own, so a battle that starts mid-hold gets at most
    one chunk. GamePilot's own; the fork's walks stop at every point. *)

type leg = {
  stick_deg : float;  (** The stick's angle, degrees clockwise of the camera. *)
  hold_ms : int;  (** How long the leg is held. *)
}
(** One leg of the hold. *)

val chunk_ms : int
(** The longest stick press queued at once (300 ms). *)

val chunks : leg list -> leg list
(** The legs cut into presses of at most {!chunk_ms}, in order; legs of 0 ms or
    less dropped. *)

val ride :
  Steer_ride.game_steps ->
  dash:bool ->
  leg list ->
  (int, Engine_run.Failure.cause) result
(** The legs held in turn, then the stick released, [dash] with the stick
    clicked once, on the second chunk: the ms ridden, all of them
    unless the overworld went (a wild battle), then the ms to the chunk that
    saw it go. [bad_stick] for a stick the wire refuses. *)
