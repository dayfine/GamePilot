(** A walk to a point on an area's plane ({!Sv_rules.Goal_route}), steered on
    its own place rather than replaying a recording's sticks. GamePilot's own:
    the user, "we know its location, right? we still first try to reach that
    location by coordinate / position?"

    The place is integrated from the sticks the walk sends: from each point it
    turns the camera, standing, onto the bearing of the next, and runs straight
    for the distance with the left stick forward, the dodge on ({!Dodge_sticks}:
    its pose is integrated from every stick, its returns aim at the straight's
    end, the next point, and its turns keep their room from the plane's hazards,
    {!Plane_hazards}). Where the dodge reckons the straight ended is where the
    walk goes on from: past a point it heads for the next, and at the goal it
    runs again while more than [within] off it. A fled battle stops the
    straight: the walk believes itself as far along it as it ran, fixes its
    place from the landmarks' bearings ({!Landmark_fix}) and heads for the point
    again from there. Past the goal, the approach. *)

type pose = { x : float; y : float; heading : float }
(** The walk's place on the plane and its camera's heading. *)

type straight = {
  hold_ms : int;  (** its length *)
  hazards : Plane_hazards.t;  (** the plane's, in the straight's own frame *)
  goal_side : float;
      (** where the way turns at its end: 1 right, -1 left, 0 at the goal *)
}
(** A straight run toward the next point. *)

(** How a straight ended. *)
type straight_end =
  | Ran_out of Recorded_path.point option
      (** its time ran out, the dodge reckoning it ended here: along the
          straight's heading and to its right from its start, seconds; [None] at
          its end point *)
  | Fled of { ran_ms : float }
      (** a wild battle fled [ran_ms] after it started *)
  | Stopped  (** a talk or the walk's own battle started *)

type game_steps = {
  turn_camera : deg:float -> unit;
      (** Turn the camera this many degrees right, standing. *)
  run_straight : straight -> (straight_end, Engine_run.Failure.cause) result;
      (** Run with the left stick forward for the straight's [hold_ms], dodging.
      *)
  fix_place :
    prior:Sv_rules.Goal_route.point -> radius:float -> Landmark_fix.fix option;
      (** Look round and fix the place from the landmarks near [prior]. *)
  approach : unit -> (unit, Engine_run.Failure.cause) result;
      (** Past the goal: find the spot's key frames and walk in. *)
  failed : string -> string -> Engine_run.Failure.cause;
  log : string -> unit;
}
(** What a goal walk reads and does in the game. *)

val fled_radius : float
(** How far a fled battle may have put the walk from where it believes, in
    seconds of running: the fix searches this far. *)

val most_battles : int
(** Fled battles before the walk gives up, [leg_interrupted]. *)

val ran_along : pose -> Sv_rules.Goal_route.point -> ran_ms:float -> pose
(** Where a straight from [pose] toward the point puts the walk after [ran_ms],
    no farther than the point. *)

val run :
  game_steps -> Sv_rules.Goal_route.t -> (pose, Engine_run.Failure.cause) result
(** Through [via] to [goal], then the approach: the pose the walk believes at
    the goal. [goal_not_reached] when the running time (battles left out) passes
    {!Sv_rules.Goal_route.time_limit_ms}. *)
