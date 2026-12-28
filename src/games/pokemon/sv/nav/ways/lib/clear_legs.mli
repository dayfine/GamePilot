(** The path through the places left of a route, straight where that keeps off
    the known rocks and drops, else round them ({!Ways_round}). The player
    always runs. GamePilot's own. *)

type area = {
  ground : Ground_room.ground;
  line : Sv_rules.Goal_route.point list;  (** all places of the route *)
}
(** What the way runs over. *)

val through :
  area ->
  runs:Planned_path.runs ->
  Sv_motion.Goal_walk.pose ->
  Sv_rules.Goal_route.point list ->
  Planned_path.t option
(** From this pose to the last place. First places that no turn on the run leads
    to are left out. Where every way touches something, the one with the most
    room; none over a wall or a drop, or much longer only to keep off a drop.
    [None] for no other, or only one aside of the camera too near a drop. *)
