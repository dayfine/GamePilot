(** Where a walk is against its recording's path ({!Recorded_path}), from every
    stick it held: the left stick's run, turned by the walk's turn, along the
    camera's heading, and the right stick's turn of that heading; and the turn
    back onto the path, by pursuit. GamePilot's own. *)

type t
(** A walk's place, the camera's heading and its line. *)

val on_path : ?at:Recorded_path.point -> ?turned:float -> Recorded_path.t -> t
(** At the start of the path, or [at] this place on its plane; the camera as the
    path has it there, or [turned] by so many degrees. *)

val at : t -> Recorded_path.point
(** The walk's place on the path's plane. *)

val heading : t -> float
(** Where the unturned stick runs: the camera's heading and the stick's. *)

val camera : t -> float
(** The camera's heading, from its at the path's start. *)

val path : t -> Recorded_path.t
(** The path it is against. *)

val place : t -> Recorded_path.place
(** The walk against its path. *)

val on_plane : t -> ahead:float -> side:float -> Recorded_path.point
(** A thing seen [ahead] and to the [side] of the unturned stick, on the plane.
*)

val moved :
  ?camera_turn:float ->
  ?stick:float * float ->
  t ->
  dt_ms:float ->
  deg:float ->
  t
(** After [dt_ms] with the left [stick] (default straight up) turned by [deg],
    the camera turning [camera_turn] degrees: run at the stick's tilt, clamping
    lateral distance from the path to 3 s. *)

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

val line_from_here : t -> left:float -> t
(** The walk on its line again where it stands: the path moved so that its point
    [left] seconds before the end is here. *)
