(** A plan's ["keyframe_pose"] step: standing, the frame matched to the gate's
    key frames ({!Sv_rules.Keyframe_gate}) until the gate holds, or a failure
    that names the fits measured. GamePilot's own. *)

type game_steps = {
  read_hits : unit -> Sv_rules.Keyframe_gate.hit list option;
      (** The next reading of the key-frame probe; [None] when none came. *)
  now : unit -> float;  (** The daemon's clock, ms. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What the pose check reads in the game. *)

val limit_ms : float
(** How long the check reads before it fails: 2 s, about 10 readings. *)

val check :
  game_steps ->
  Sv_rules.Keyframe_gate.t ->
  (unit, Engine_run.Failure.cause) result
(** [Ok] once the gate holds on its [frames] readings in a row;
    [keyframe_pose_off] after {!limit_ms} with the best reading's fits (most
    inliers), or with none read. *)

val live :
  log:(string -> unit) ->
  Sv_rules.Keyframe_gate.t ->
  (unit, Engine_run.Failure.cause) result
(** {!check} on the console: the gate's {!Keyframe_watch} probe held while it
    reads. [missing_landmark_asset] when a reference does not load. *)
