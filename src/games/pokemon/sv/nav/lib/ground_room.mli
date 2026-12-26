(** How near a way run over an area comes to what stops the player: a rock or a
    wall holds them up, a drop ends the walk. Distances are seconds of running,
    below 0 inside a rock's outline. From [room_at] and [room_of] in
    [dev/sv/way_round_rocks.py], whose places of an earlier fall are left out.
*)

type ground
(** What is known to stand or fall off in the area. *)

val open_ground : ground
(** Nothing known. *)

val known : Sv_rules.Goal_route.hazard list -> ground
(** Made ready once: a way asks for the room at thousands of places. *)

val touches : float
(** Nearer than this the player runs into it. *)

val at : ground -> Sv_rules.Goal_route.point -> float
(** From this place to the nearest; [infinity] on open ground. *)

val drops : ground -> ground
(** Those of it the player falls over. *)

val rocks : ground -> ground
(** Those that hold them up. *)

val is_open : ground -> bool
(** Whether nothing is known. *)

val along :
  ground ->
  before:float * float ->
  Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  float
(** The least of the first 6 s of these moves, from this pose: new ones come
    long before. For a player who touches something already it counts from where
    they are free, if they come no nearer until then and are free soon. [before]
    is the left stick up to then. *)

val from_around :
  ground ->
  before:float * float ->
  rings:float list ->
  Goal_walk.pose ->
  Sv_rules.Walk_args.stick_move list ->
  float list
(** For a pose not well known: the least distances of all these moves from
    places on rings so wide round it, 0 being the pose itself; those inside a
    rock are left out. From [landings] in [dev/sv/way_after_flee.py]. *)
