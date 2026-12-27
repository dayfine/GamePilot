(** The first way after a flee, when only the counted landing says where the
    player is: it may be a second of running off, and now and then far more. The
    fewer of those landings a way meets a known rock or a drop from, the better,
    a drop being worst; against that it weighs how far the way turns aside, and
    that the camera does not show it. GamePilot's own. *)

val first :
  Ground_room.ground ->
  runs:Planned_path.runs ->
  course:float ->
  Sv_motion.Goal_walk.pose ->
  Planned_path.t option ->
  Planned_path.t
(** From the counted landing: the way on that is given, if any, or 6 s straight
    in the direction [course] or in one aside of it, the camera left as it is.
    One that [runs] refuses is left out; were all refused, straight on. *)
