(** The hand over from a goal walk's plane to the spot's key frames
    ({!Sv_rules.Goal_route.approach}): standing, if the gate already holds, the
    approach succeeds immediately; otherwise it scans for the spot's pictures
    front-left first across the front 180 degrees before sweeping behind, turns
    onto the best hit, and walks in short pulses checked standing on fresh
    readings (re-centering yaw every three pulses and re-scanning after a fled
    wild battle) until the key-frame gate holds. GamePilot's own. *)

(** Outcome of one walk-in step. *)
type step =
  | Stepped  (** moved forward one pulse *)
  | Fled  (** a wild battle interrupted and left the camera heading unknown *)

type game_steps = {
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
      (** The look pictures' fits on a fresh frame, one per picture, standing.
      *)
  read_gate : unit -> Sv_rules.Keyframe_gate.hit list option;
      (** The gate pictures' fits on a frame from after the last move, one per
          picture, standing. *)
  turn : deg:float -> unit;
      (** Turn the camera this many degrees right, standing, and settle. *)
  walk_in : hold_ms:int -> (step, Engine_run.Failure.cause) result;
      (** Run straight ahead this long, dodging, then stand. *)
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

val pulse_ms : int
(** One step of the walk in: 400 ms. *)

val run :
  game_steps ->
  Sv_rules.Goal_route.approach ->
  (unit, Engine_run.Failure.cause) result
(** Look, turn, walk in; [approach_not_found] after a whole turn round with no
    picture holding, [keyframe_not_reached] when the gate has not held standing
    after [walk_in_ms] of steps. *)
