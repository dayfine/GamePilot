(** The first way after a flee, before a place is read: the player may stand a
    second of running from the landing, and now and then far more. The fewer of
    those places a way meets a known rock or a drop from, the better, a drop
    being worst; a rock counts most in the first second, as a place read by then
    changes the way. Against that it weighs how far the way turns aside, and
    that the camera does not show it. GamePilot's own. *)

type off = {
  usually : float list;
  rarely : float list;  (** about one time in eight *)
}
(** How far from the landing the player may stand, in seconds of running. *)

val first :
  Ground_room.ground ->
  off:off ->
  runs:Planned_path.runs ->
  course:float ->
  Sv_motion.Goal_walk.pose ->
  Planned_path.t option ->
  Planned_path.t
(** From the landing: the way on that is given, if any, or {!straight_ms}
    straight in the direction [course] or in one aside of it, the camera left as
    it is. One that [runs] refuses is left out; were all refused, straight on.
*)

val straight_ms : int
(** How long a way straight from the landing runs. *)
