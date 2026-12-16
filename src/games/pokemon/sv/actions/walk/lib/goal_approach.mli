(** The hand over from a goal walk's plane to the spot's key frames
    ({!Sv_rules.Goal_route.approach}): standing, the spot's pictures are looked
    for; the first that holds turns the camera to the heading it wants and the
    walk goes in until the key-frame gate holds. When none holds, the camera
    turns 45 degrees right and looks again, and the walk fails only once round.
    GamePilot's own. *)

type game_steps = {
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
      (** The look pictures' fits on a fresh frame, one per picture, standing.
      *)
  turn : deg:float -> unit;
      (** Turn the camera this many degrees right, standing, and settle. *)
  walk_in : unit -> (unit, Engine_run.Failure.cause) result;
      (** Run in, dodging, until the approach's gate holds. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What an approach reads and does in the game. *)

val wanted_yaw : Sv_rules.Keyframe_gate.reference -> float
(** The middle of a picture's [yaw_deg] window; 0 with none. *)

val pick :
  Sv_rules.Keyframe_gate.reference list ->
  Sv_rules.Keyframe_gate.hit list ->
  float option
(** Of the pictures that hold, the one with most inliers: the turn, right
    positive, that brings its yaw to the one it wants. *)

val run :
  game_steps ->
  Sv_rules.Goal_route.approach ->
  (unit, Engine_run.Failure.cause) result
(** Look, turn, walk in; [approach_not_found] after a whole turn round with no
    picture holding. *)
