(** Where a walk is to run next, on its route's plane: what a planner of ways
    answers. It says nothing of how the player is brought along it: that is for
    whoever travels it, on foot or on a ride. Distances are seconds of running,
    headings degrees, right positive. GamePilot's own. *)

(** How the camera goes with the run. *)
type camera =
  | Turns
      (** toward each next point first: the player always runs where it looks,
          and round a curve *)
  | Follows
      (** after the player, who runs to each next point at once: no curve, but
          for a moment out of the picture *)
  | Stays  (** as it is *)

(** What stands at the end of the run. *)
type ending =
  | Last_point  (** the last point itself *)
  | After_ms of int
      (** a wait, after so long: the points go on, and the next path takes over
          before it *)

type t = {
  from : Sv_motion.Goal_walk.pose;
      (** where the player is taken to be at its start, and the camera's heading
      *)
  points : Sv_rules.Goal_route.point list;  (** to run through, in order *)
  camera : camera;
  ending : ending;
}
(** One path. *)

val straight :
  camera -> Sv_motion.Goal_walk.pose -> heading:float -> for_ms:int -> t
(** On at this heading: its one point is far off. *)

val first : int -> t -> t
(** No more than so many ms of it. *)

val rest_from : t -> Sv_rules.Goal_route.point -> t
(** The path for a player who is here by now: without the points already behind,
    but always with the last. *)

type run = {
  places : Sv_rules.Goal_route.point list;
      (** the player's on the way, as {!Ground_room.looked_along} has them *)
  lasts_ms : int;  (** the whole run *)
}
(** A path as it is really run, its curves included. *)

type runs = t -> run option
(** What tells a planner how a way to travel runs a path; [None] for one it
    cannot, as a turn with no room for its circle. *)
