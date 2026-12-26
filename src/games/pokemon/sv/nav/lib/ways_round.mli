(** Ways round the known rocks from where the player is to the places of a
    route, searched on a grid of cells and pulled tight to a few straight legs:
    short, with room to every rock and drop, near the route's own line. From
    [ways_round] in [dev/sv/way_round_rocks.py], which keeps near all ground
    ever walked instead of the line, and clear of a wild Pokémon fled from. *)

val from :
  Ground_room.ground ->
  line:Sv_rules.Goal_route.point list ->
  off_drops:float ->
  Sv_rules.Goal_route.point ->
  Sv_rules.Goal_route.point list ->
  Sv_rules.Goal_route.point list list
(** From this point through the places left: the places to run through instead,
    the cheapest way first, one for each of the next three places it can join
    the route at. Empty where no way is free. [line] is the whole route's,
    [off_drops] the room to keep from every drop. *)
