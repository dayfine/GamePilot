(** Where a flee from a wild battle sets the player down. The battle's own
    camera shows it to within 1.5. Without that it is told from the sticks, now
    and then far more off: a battle opens some time before the walk notices, so
    they put the player too far on. It is used until a place is read. Distances
    are seconds of running. GamePilot's own. *)

type off = private {
  usually : float list;  (** to try all round it; 0 is the landing itself *)
  rarely : float list;  (** about one flee in eight *)
  error : float;
      (** to start the walk's estimate with; now and then the player is further
          off *)
}
(** How far from the landing the player really stands. *)

type t = private { place : Sv_motion.Goal_walk.pose; off : off }
(** Where the player is due, and how far from it to reckon with. *)

val counted : Sv_motion.Goal_walk.pose -> t
(** From the pose the sticks lead to by the time the walk noticed the battle and
    let them go: behind it and to the right, as the camera faces. The heading,
    the camera's, stays. *)

val seen : count:Sv_motion.Goal_walk.pose -> Sv_motion.Goal_walk.pose -> t
(** From the place the battle's camera shows. One too far from what the count
    makes of it is a wrong reading: then as {!counted}. *)

val may_be : Sv_motion.Goal_walk.pose -> Sv_motion.Goal_walk.pose -> bool
(** Whether the first place read after a flee can be right, for a player who was
    due at the first of these: within 3 and 8 degrees, wider than [error] for
    the flees that end further off. *)
