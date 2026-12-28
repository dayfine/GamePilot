(** Ways round the known rocks from where the player is to the places of a
    route, searched on a grid of cells and pulled tight to a few straight legs:
    short, near the route's own line, never across a wall or a drop. They keep
    room to every drop, and to every rock and wall except where the route's own
    line leads between them. GamePilot's own. *)

val from :
  Ground_room.ground ->
  line:Sv_rules.Goal_route.point list ->
  off_drops:float ->
  Sv_rules.Goal_route.point ->
  Sv_rules.Goal_route.point list ->
  Sv_rules.Goal_route.point list list
(** From this point through the places left: the ways to run instead, cheapest
    first, one for each of the next three places it can join the route at. None
    crosses a wall or a drop, even after it joins. [line] is the whole route's,
    [off_drops] the room to keep from every drop. *)

val length : Sv_rules.Goal_route.point list -> float
(** From point to point, in seconds of running. *)
