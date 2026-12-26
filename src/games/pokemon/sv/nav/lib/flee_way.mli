(** The first way after a flee, when only the counted landing says where the
    player is: it may be a second of running off, and now and then far more. The
    way that leads into a known rock or over a drop from the fewest of the
    landings that may be. From [first_rows] in [dev/sv/way_after_flee.py]; its
    runs out and back and its wild Pokemon are left out. *)

val first :
  Ground_room.ground ->
  course:float ->
  Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list option ->
  Sv_rules.Walk_args.stick_move list
(** From the counted landing: the way on that is given, if any, or 6 s straight
    in the direction [course] or in one aside of it, the camera left as it is.
*)
