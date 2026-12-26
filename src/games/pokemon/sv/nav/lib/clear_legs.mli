(** The sticks through the places left of a route, straight where that keeps off
    the known rocks and drops, else round them ({!Ways_round}). From [rows_to]
    in [dev/sv/way_round_rocks.py], without its ways that stand to turn: the
    player always runs. *)

type area = {
  ground : Ground_room.ground;
  line : Sv_rules.Goal_route.point list;  (** all places of the route *)
}
(** What the way runs over. *)

val through :
  area ->
  before:float * float ->
  Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  Sv_rules.Walk_args.stick_move list option
(** From this pose, [before] the left stick up to then. First places that no
    turn on the run leads to are left out. Where every way touches something,
    the one with the most room. [None] when no place can be run to. *)
