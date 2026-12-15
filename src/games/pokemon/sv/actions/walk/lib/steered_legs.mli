(** Legs and glides steered from where the camera already looks: the camera's
    heading read once, each heading played with the stick from it, so no turn
    waits before the player moves. GamePilot's own; the fork turns the camera
    first ({!Camera_turn}). *)

val camera_heading :
  Camera_turn.game_steps ->
  fallback_deg:float ->
  (float, Engine_run.Failure.cause) result
(** The camera's compass heading, read once with no turn; an N that does not
    read turns the camera to [fallback_deg] and gives it. *)

val moves :
  Sv_rules.Walk_args.leg list ->
  camera_deg:float ->
  Sv_rules.Walk_args.stick_move list
(** Each leg as a full-tilt stick move toward its heading from a camera at
    [camera_deg], held for the leg's time. *)
