(** Where a flee from a wild battle sets the player down. A battle opens some
    time before the walk notices, so the sticks sent put the player too far on:
    the landing is behind that place and to the right, as the camera faces. It
    is used until a place is read. GamePilot's own. *)

val counted : Sv_motion.Goal_walk.pose -> Sv_motion.Goal_walk.pose
(** The landing, from the pose the sticks lead to by the time the walk noticed
    the battle and let them go. The heading, the camera's, stays. *)

val most_off : float
(** No further than this were the counted place and the place read after a flee
    apart, over six flees, in seconds of running. *)
