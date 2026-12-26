(** Where a flee from a wild battle sets the player down. A battle opens some
    time before the walk notices, so the sticks sent put the player too far on:
    the landing is behind that place and to the right, as the camera faces. It
    is used until a place is read. GamePilot's own. *)

val counted : Goal_walk.pose -> Goal_walk.pose
(** The landing, from the pose the sticks sent up to the battle lead to. The
    heading, the camera's, stays. *)

val most_off : float
(** The most the counted place and the place read after a flee were apart, over
    six flees, in seconds of running. *)
