(** Where a flee from a wild battle sets the player down, counted from where the
    sticks let go of at the battle have them: behind it and to the right, by the
    heading they ran at. A battle opens some time before the walk notices.
    [dev/sv/menu_look.py] tells it more nearly, by the enemy's HP bar and the
    battle's camera; the count alone will do until a place is read. *)

val counted : Goal_walk.pose -> Goal_walk.pose
(** From the pose at which the sticks were let go. The heading stays. *)

val most_off : float
(** Of six measured flees none was further off, in seconds of running. *)
