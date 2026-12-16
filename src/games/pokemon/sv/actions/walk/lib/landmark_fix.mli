(** A walk's place on an area's plane fixed from far landmarks' bearings: the
    camera turned round in 45-degree steps, standing, each landmark's bearing
    read where its picture holds, and the place and heading that best explain
    them solved for near where the walk believes it is. GamePilot's own: the
    fork walks Area Zero by a trained object detector's landmarks.

    The plane is {!Sv_rules.Goal_route}'s: x right of the start's heading, y
    along it, headings clockwise from y. *)

type bearing = {
  at : Sv_rules.Goal_route.point;  (** the landmark on the plane *)
  deg : float;  (** its bearing, right of the look's first heading *)
  sd : float;  (** how far off the bearing may be, degrees *)
}
(** One landmark seen during a look round. *)

type fix = {
  x : float;
  y : float;
  heading : float;  (** the look's first heading on the plane *)
  rms_deg : float;  (** the bearings' residual, root mean square *)
  landmarks : int;  (** distinct landmarks used *)
}
(** Where the walk stood. *)

val solve :
  prior:Sv_rules.Goal_route.point -> radius:float -> bearing list -> fix option
(** The place within [radius] of [prior] and the heading whose bearings fit
    best, the prior weighing in as a spread of half [radius]; [None] with fewer
    than 2 distinct landmarks. *)

type game_steps = {
  turn : deg:float -> unit;
      (** Turn the camera this many degrees right, standing, and let it settle.
      *)
  read : unit -> (Sv_rules.Goal_route.landmark * float) list;
      (** The landmarks whose pictures hold on a fresh frame, each with its
          bearing right of the camera's heading. *)
  log : string -> unit;
}
(** What a look round reads and does in the game. *)

val step_deg : float
(** 45: the look round's turn. *)

val bearing_sd : float
(** How far off one read bearing may be, degrees. *)

val look_round :
  game_steps -> prior:Sv_rules.Goal_route.point -> radius:float -> fix option
(** Read, turn {!step_deg} right, eight times round, and solve: the camera is
    back at the look's first heading, so the fix's [heading] is the camera's
    now. [None] when fewer than 2 landmarks were seen. *)
