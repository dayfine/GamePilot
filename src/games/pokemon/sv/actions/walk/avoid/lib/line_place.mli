(** A walk's place on its line, and the turn that leads it back there from a
    detour. GamePilot's own.

    Distances are seconds of running; a turn is in degrees, positive to the
    right of where the walk's stick points. *)

type pokemon = Overworld_camera.pokemon = {
  ahead : float;  (** along the camera's view from the player *)
  side : float;  (** to the right of it *)
}
(** Where a Pokémon stands on the ground, from the player. *)

type t
(** Where the walk is on its plane against its line, and the turn it holds. *)

val on_path : ?from:Sv_motion.Goal_walk.pose -> Sv_motion.Recorded_path.t -> t
(** A walk that has not turned yet, the player there, at the plane's origin when
    left out: its detours end at the path's end point. *)

val on_line : t
(** A walk that has not turned yet, on a line with no end. *)

val start : length:float -> t
(** {!on_path} a straight line [length] seconds of running long. *)

val to_end_ms : t -> float
(** How long the run to the line's end point takes from where the walk is, in
    ms; to the line itself when it has no end. *)

val off_line : t -> float
(** Seconds of running to the right of the walk's line (the path's nearest
    part); negative to the left. *)

val pose : t -> Sv_motion.Walk_pose.t
(** The walk against its line. *)

val held : t -> float
(** The turn held last; 0 before the first. *)

val on_plane : t -> pokemon -> Sv_motion.Recorded_path.point
(** Where one seen along the unturned stick stands on the walk's plane. *)

type turns = {
  step_deg : float;
  max_steps : int;
      (** capped at 45 deg so a dodge never walks sideways off a ledge *)
}
(** The step turns are taken in, and how many of them the widest dodge or way
    back to the line is. *)

val turns : turns
(** The walk's. *)

val to_line : t -> float
(** The way back to the line by pursuit ({!Sv_motion.Walk_pose.to_line}), no
    wider than the widest of {!turns}. *)

val turn : t -> float
(** The turn to hold with nothing in the way: back to the line in whole steps
    off its heading; on the line, along it, the turn held while that is within 3
    degrees. *)

val to_end : t -> float
(** The turn that heads straight for the leg's end point from where the walk is,
    behind it if the walk ran past, in whole steps of turn. *)

val progress : deg:float -> ms:float -> float
(** How much of the recording [ms] of running turned by [deg] uses up, in ms of
    running straight: at least a share of [ms], so a walk turned aside for long
    still ends by its clock. *)

val laid : t -> Sv_motion.Recorded_path.t -> t
(** The walk against another line of the same plane, its stick and the turn held
    as they were ({!Sv_motion.Walk_pose.laid}). *)

val onto : t -> stick:float * float -> Sv_motion.Recorded_path.t -> t
(** The walk on the line of a new stretch of its sticks, whose first moving one
    is this ({!Sv_motion.Walk_pose.onto}). *)

val now_at :
  ?stick:float * float -> t -> Sv_motion.Goal_walk.pose -> deg:float -> t
(** The player now there, holding this turn of the unturned [stick]
    ({!Sv_motion.Walk_pose.now_at}). *)

val moved :
  ?camera_turn:float ->
  ?stick:float * float ->
  t ->
  dt_ms:float ->
  deg:float ->
  t
(** The walk after [dt_ms] with the left [stick] (default straight up) turned by
    [deg], the camera turning [camera_turn] degrees meanwhile (default none): it
    runs at the stick's tilt, not at all under 0.2. *)

val along : stick:float * float -> pokemon -> pokemon
(** A Pokémon as seen along the stick's direction instead of the camera's: a
    walk's path runs where its stick points. *)

val turned : float -> float * float -> float * float
(** The stick turned by this many degrees, clockwise as seen from above. *)
