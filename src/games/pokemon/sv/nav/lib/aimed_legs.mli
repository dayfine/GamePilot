(** The sticks through places near by, where a turn on the run has no room: the
    player runs at once with the left stick aimed at the next place, while the
    camera turns after it. It needs no circle, but for a moment the player runs
    where the camera does not look. From [aimed_all_the_way] in
    [dev/sv/way_round_rocks.py]. *)

val through :
  before:float * float ->
  Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  Sv_rules.Walk_args.stick_move list
(** From this pose through every place, [before] the left stick up to then. *)
