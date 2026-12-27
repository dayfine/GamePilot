(** How near a way run over an area comes to what stops the player: a rock or a
    wall holds them up, a drop ends the walk. Distances are seconds of running,
    below 0 inside a rock's outline. GamePilot's own. *)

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

val outline : ground -> Sv_motion.Recorded_path.point list
(** Points on every line of it, on the walk's plane (ahead, then right), too
    near together for the player to pass between two. *)

val crosses :
  ground -> Sv_rules.Goal_route.point -> Sv_rules.Goal_route.point -> bool
(** Whether straight on from the first place to the second the player comes to
    the line of a wall or a drop. From a place on the line itself they do not.
*)

val crosses_along : ground -> Sv_rules.Goal_route.point list -> bool
(** Whether the player does anywhere from the first of these to the last. *)

val drops : ground -> ground
(** Those of it the player falls over. *)

val rocks : ground -> ground
(** Those that hold them up. *)

val is_open : ground -> bool
(** Whether nothing is known. *)

type look = {
  every_ms : int;  (** from one place on the way to the next *)
  for_ms : int;  (** so far: the next way comes long before *)
}
(** The places of a way to look at. *)

val looked_along : look
(** What {!along} and {!from_around} take a way's places to be. *)

val along : ground -> Sv_rules.Goal_route.point list -> float
(** The least over these places of a way. For a player who touches something
    already it counts from where they are free, if they come no nearer until
    then, are free soon and have crossed no wall or drop. *)

val from_around :
  ground -> rings:float list -> Sv_rules.Goal_route.point list -> float list
(** For a start not well known: the least over the way's places, moved to begin
    on rings so wide round its first, 0 being the way itself; those that begin
    inside a rock or on a drop's line are left out. *)
