(** What a walk by places knows of itself from one way to the next: where along
    the route it is, and from when on the next place counts. Where the player
    is, the walk's estimate tells. GamePilot's own. *)

type laid = { start_ms : float; by_count : bool }
(** The last way: when it begins, and whether no place was known for it. *)

type t = {
  asked_ms : float;
      (** the start, the last flee, or the last picture asked about, which the
          caller sets *)
  progress : Sv_place.Route_progress.t;
  placed_ms : float;
      (** the picture of the last place believed, or when the walk last began *)
  laid : laid option;
  past_ms : float option;
      (** when the run on past the route's last place begins *)
  settled_ms : float option;
      (** after a flee, until a place is believed: when the camera is back *)
}
(** The state of one walk between two of its ways. *)

val start :
  Sv_rules.Goal_route.point list -> Sv_place.Walk_estimate.t -> t_ms:float -> t
(** Of a walk along these places that is asked for the first time now. *)

val look :
  t ->
  Sv_place.Walk_estimate.t ->
  Sv_place.Place_belief.picture ->
  t * Sv_place.Walk_estimate.t * bool
(** After this picture, which is not {!too_soon}, and whether its place is
    believed. After a flee, until one is, a place is believed if it may be right
    ({!Sv_place.Flee_landing.may_be}). *)

val too_soon : t -> Sv_place.Place_belief.picture -> bool
(** Whether it is from before the last place believed, or, after a flee, from
    before the camera is back from the battle. *)

val landed :
  t ->
  Sv_place.Walk_estimate.t ->
  in_battle:Sv_motion.Goal_walk.pose option ->
  t_ms:float ->
  Sv_place.Flee_landing.t * Sv_place.Walk_estimate.t * t
(** The walk as if the player stood at the landing since the battle, told from
    the place its camera showed; without one, or with one too far from the
    count, from the count ({!Sv_place.Flee_landing.seen}). *)

val may_change_at_once : t -> t
(** The last way counts as begun, so that the next place may change it. *)
