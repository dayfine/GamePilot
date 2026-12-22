(** Re-aims the camera onto a walk's followed landmark after a fled wild battle,
    when the minimap north arrow is unreadable (such as in Area Zero). Scans in
    45-degree steps until the landmark shows and aligns it with
    {!Camera_aim.align}. GamePilot's own: the fork has no such step. *)

type game_steps = {
  stand_still : unit -> unit;
      (** The sticks let go and the camera left to settle. *)
  read_sightings : unit -> Camera_aim.sighting list;
      (** The landmark's best placement at each of its scales on a fresh frame;
          [[]] with no frame. *)
  turn : x:float -> hold_ms:int -> unit;
      (** Hold the right stick at [x] for [hold_ms], then let the camera settle.
      *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What re-aiming reads and does in the game. *)

val scan_turn_ms : int
(** A full-tilt camera hold of about 45 degrees. *)

val most_scan_turns : int
(** Scan turns before the landmark counts as lost: 7, once round with the view's
    own width. *)

val in_view : Camera_aim.landmark -> Camera_aim.sighting list -> bool
(** Whether a placement scores as the landmark. *)

val run :
  game_steps ->
  Camera_aim.tap_rate ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** Stand, turn right in {!scan_turn_ms} holds until the landmark is in view,
    then align it at its target. [landmark_lost_after_flee] when it does not
    show once round; {!Camera_aim.error_code} when it shows but does not align.
*)

val seek :
  game_steps ->
  Camera_aim.tap_rate ->
  Camera_aim.landmark ->
  (unit, Engine_run.Failure.cause) result
(** As {!run}, for a plan's ["seek_camera"] with no battle before it: stand,
    turn the camera right in steps of about 45 degrees until the landmark shows,
    then align on it; [landmark_not_found] after a full turn. *)
