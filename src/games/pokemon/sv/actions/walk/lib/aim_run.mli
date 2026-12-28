(** A run of a route's aim points ridden as one hold ({!Aim_chain}), for
    {!Steered_route}: the camera faces the first leg, each leg is held for its
    length at the ride's speed, and the ride does not stop between the points. A
    hold that was cut is reckoned to the leg it was cut on. Ours: the fork's
    walks stop at every point. *)

type game_steps = {
  aim : Aim_leg.game_steps;
      (** The camera turn, the look at the screen after the hold, and the log.
      *)
  ride : Steer_ride.game_steps;  (** The stick queue the hold is ridden on. *)
}
(** What a run reads and does in the game. *)

(** How a run's hold ended. *)
type ending =
  | Rode of {
      last : Stick_walk.Map_leg.waypoint;  (** The run's last point. *)
      from : Stick_walk.Map_leg.point;  (** Where the last leg started. *)
    }
      (** Held in full with nothing on the screen after it: the ride is at
          [last]'s pin by reckoning. *)
  | Cut of {
      at : Stick_walk.Map_leg.point;  (** The cut hold's reckoned end. *)
      prev : Stick_walk.Map_leg.point;
          (** The route's point before the leg the hold was cut on. *)
      left : Stick_walk.Map_leg.waypoint list;
          (** The points not reached, the cut leg's first. *)
      interrupt : Sv_actions.Walk_interrupt.t;  (** What the screen showed. *)
    }  (** The hold ended early, or something showed after it. *)

val ride :
  game_steps ->
  Stick_walk.Move_physics.t ->
  dash:bool ->
  prev:Stick_walk.Map_leg.point ->
  from:Stick_walk.Map_leg.point ->
  Stick_walk.Map_leg.waypoint ->
  Stick_walk.Map_leg.waypoint list ->
  (ending, Engine_run.Failure.cause) result
(** Ride from [from] through the first point and the ones after it, [dash] as
    {!Aim_chain.ride}'s; [prev] is the route's point before the first. *)
