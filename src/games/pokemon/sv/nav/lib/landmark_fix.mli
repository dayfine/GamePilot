(** Fixes a walk's plane pose from landmark bearings and scale ranges seen
    during a standing look-round ({!Sv_rules.Goal_route}). *)

type bearing = {
  at : Sv_rules.Goal_route.point;  (** the landmark on the plane *)
  deg : float;  (** its bearing, right of the look's first heading *)
  sd : float;  (** how far off the bearing may be, degrees *)
  range : (float * float) option;
      (** optional range from fit scale and its uncertainty, seconds *)
}
(** One landmark observation during a look round. *)

type sighting = {
  landmark : Sv_rules.Goal_route.landmark;  (** matched landmark *)
  bearing_deg : float;  (** bearing right of the camera's heading *)
  range_s : float option;  (** range from fit scale, seconds of running *)
}
(** One landmark read on a single camera frame. *)

type fix = {
  x : float;
  y : float;
  heading : float;  (** the look's first heading on the plane *)
  rms_deg : float;  (** the bearings' residual, root mean square *)
  landmarks : int;  (** distinct landmarks used *)
}
(** Where the walk stood. *)

val solve :
  ?heading_prior:float * float ->
  prior:Sv_rules.Goal_route.point ->
  radius:float ->
  bearing list ->
  fix option
(** Best pose near [prior] (spread [radius]) fitting [bearing list] and optional
    [(heading_deg, sd_deg)] prior; [None] without enough constraints or when the
    bearing residual RMS exceeds 25 degrees. *)

type game_steps = {
  turn : deg:float -> unit;
      (** Turn the camera this many degrees right, standing, and let it settle.
      *)
  read : unit -> sighting list;
      (** Landmarks whose pictures hold on a fresh frame. *)
  log : string -> unit;
}
(** What a look round reads and does in the game. *)

val step_deg : float
(** 30: the look round's turn. *)

val bearing_sd : float
(** How far off one read bearing may be, degrees. *)

val look_round :
  ?heading_prior:float * float ->
  game_steps ->
  prior:Sv_rules.Goal_route.point ->
  radius:float ->
  fix option
(** Scan landmarks in {!step_deg} increments, solve, and return the camera to
    its initial heading (3-look forward cone with [heading_prior], full
    360-degree scan with single-landmark heading fallback without it). *)
