(** The sticks through places near by, where a turn on the run has no room: the
    player runs at once with the left stick aimed at the next place, while the
    camera turns after it. It needs no circle, but until the camera has turned
    the player runs where it does not look: 5 seconds for a place straight
    behind. GamePilot's own. *)

val through :
  Sv_motion.Motion.t ->
  before:float * float ->
  Sv_motion.Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  Sv_rules.Walk_args.stick_move list
(** From this pose to within 0.3 of every place, [before] the left stick up to
    then. A place not reached after 60 short holds, 12 seconds, is left for the
    next one. *)
