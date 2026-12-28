(** The player on the walk's plane against the line the walk's sticks are to run
    ({!Recorded_path}), and the turn back onto the line, by pursuit. Where the
    player is comes from every stick held ({!moved}) or from an estimate
    ({!now_at}). GamePilot's own. *)

type t
(** The player, the way the unturned stick runs them, and the line. *)

val origin : Goal_walk.pose
(** The plane's origin, the camera along the route. *)

val on_path : ?from:Goal_walk.pose -> Recorded_path.t -> t
(** The player there, at the plane's origin when left out; the unturned stick
    straight up. *)

val now_at : ?stick:float * float -> t -> Goal_walk.pose -> t
(** The player now there, this the unturned stick. With one that rests, or none
    given, the unturned stick's way keeps its angle to the camera. *)

val laid : t -> Recorded_path.t -> t
(** Against another line of the same plane, the stick as it was. *)

val onto : t -> stick:float * float -> Recorded_path.t -> t
(** The same for a new stretch of sticks, whose first moving one is this. *)

val player : t -> Plane_frame.t
(** The player, looking as the camera does. *)

val at : t -> Recorded_path.point
(** The player's place on the plane. *)

val heading : t -> float
(** Where the unturned stick runs: the camera's heading and the stick's. *)

val camera : t -> float
(** The camera's heading. *)

val restarted : t -> float
(** How far new stretches ({!onto}) have turned the unturned stick in all,
    degrees right: a turn from the stick, plus this, says the same before and
    after one. *)

val path : t -> Recorded_path.t
(** The line. *)

val place : t -> Recorded_path.place
(** The player against the line. *)

val on_plane : t -> Plane_frame.point -> Recorded_path.point
(** A thing seen so far ahead and to the right along the unturned stick's way,
    on the plane. *)

val moved :
  ?camera_turn:float ->
  ?stick:float * float ->
  t ->
  dt_ms:float ->
  deg:float ->
  t
(** After [dt_ms] with the left [stick] (default straight up) turned by [deg],
    the camera turning [camera_turn] degrees: run as {!Motion.on_foot_by_push}
    does, clamping lateral distance from the path to 3 s. *)

val to_end : t -> float
(** The turn that heads for the path's end point, behind the walk if it ran past
    it; along the line when the path has no end. *)

val to_line : t -> float
(** Pursuit: the turn that heads for the point 3 s on along the path's nearest
    part, the end point at most, so the walk comes in along the line and does
    not run past its end. *)

val along_line : t -> float
(** The turn that runs along the path where the walk is, to a whole degree. *)

val end_gap : t -> float
(** Seconds of running to the path's end point; to the line when it has none. *)
