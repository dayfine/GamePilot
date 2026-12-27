(** The sticks that run a path ({!Planned_path}), for one way to travel: the
    only place where a path becomes sticks. Turns of the camera are gentle and
    made on the run. GamePilot's own. *)

(** What the camera is to do besides, while the player runs. *)
type camera_wish =
  | As_it_is  (** nothing: it stays at its level *)
  | Tilt of {
      by : float;  (** a few degrees, down positive *)
      from : float;  (** how far down it looks before *)
    }  (** by a gentle push, where the path does not turn it *)

type laid = {
  moves : Sv_rules.Walk_args.stick_move list;
  line : Sv_motion.Recorded_path.t;
      (** the player's way by them, the curves of its turns included *)
  ends_facing : float;  (** the camera's heading at their end, wrapped *)
}
(** A stretch of sticks and what it does. *)

val lay :
  Sv_motion.Motion.t ->
  before:float * float ->
  camera:camera_wish ->
  Planned_path.t ->
  laid
(** The path from its own start, [before] the left stick up to then. No moves,
    and a line of its start alone, for a path this way to travel cannot run, one
    whose places the player is already at, or near enough for its camera, and
    one that ends after 0 ms. *)

val tilted :
  Sv_motion.Motion.t ->
  camera_wish ->
  Sv_rules.Walk_args.stick_move list ->
  Sv_rules.Walk_args.stick_move list
(** The same moves with the wish laid into them: the player's way stays. *)

val of_sticks :
  Sv_motion.Motion.t ->
  before:float * float ->
  camera:camera_wish ->
  from:Sv_motion.Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  laid
(** Sticks that come from no path, as recorded ones, run from here. *)

val runs : Sv_motion.Motion.t -> before:float * float -> Planned_path.runs
(** How {!lay} would run a path: for a planner to choose by. [None] where {!lay}
    has no moves, so for a path already run too. *)
