(** What a walk by places knows of itself from one way to the next: where along
    the route it is, and from when on the next place counts. Where the player
    is, the walk's estimate tells. GamePilot's own. *)

type laid = {
  start_ms : float;
  from : Sv_motion.Goal_walk.pose;
  by_count : bool;
}
(** One way: when and where it begins, and whether the count or a landing led
    it, not a place read or the route's end. *)

type t = {
  asked_ms : float;
      (** the start, the last flee, or the last picture asked about, which the
          caller sets *)
  progress : Sv_place.Route_progress.t;
  placed_ms : float;
      (** the picture of the last place believed; until there is one, when the
          walk began, or began anew after a flee ({!landed}) *)
  laid : laid option;
      (** the last way since the start or the last flee; [None] until there is
          one *)
  past_ms : float option;
      (** when the run on past the route's last place begins; [None] while there
          is none *)
  settled_ms : float option;
      (** after a flee, until a place is believed: when the camera is back *)
}
(** The state of one walk between two of its ways. *)

val start :
  Sv_rules.Goal_route.point list -> Sv_place.Walk_estimate.t -> t_ms:float -> t
(** Of a walk along these places. It began with its first sticks, or begins at
    [t_ms] when none were sent. *)

val look :
  t ->
  Sv_place.Walk_estimate.t ->
  Sv_place.Place_belief.picture ->
  t * Sv_place.Walk_estimate.t * bool
(** After this picture, which is not {!too_soon}, and whether its place is
    believed. After a flee, until one is, a place is believed if it may be right
    ({!Sv_place.Flee_landing.may_be}). *)

val too_soon : t -> Sv_place.Place_belief.picture -> bool
(** Whether it is from before the last place believed (before the walk began,
    until there is one), or, after a flee, from before the camera is back from
    the battle. *)

val landed :
  t ->
  Sv_place.Walk_estimate.t ->
  in_battle:Sv_motion.Goal_walk.pose option ->
  t_ms:float ->
  Sv_place.Flee_landing.t * Sv_place.Walk_estimate.t * t
(** The walk with the player at the landing, told from the place the battle's
    camera showed, or from the count ({!Sv_place.Flee_landing.seen}), and no way
    laid. They stand there until the stick was last pushed again since
    [asked_ms]; until [t_ms] when it was not let go since, or still is. *)

val may_change_at_once : t -> t
(** The last way counts as begun, so that the next place may change it. *)
