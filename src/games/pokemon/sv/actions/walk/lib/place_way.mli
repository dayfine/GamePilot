(** A source of ways ({!Way_source}) for a walk along places on a map: it is
    told where pictures show the player, decides which to go on from
    ({!Sv_nav.Place_belief}), counts the sticks from there, and lays legs
    through the places left, round the known rocks. Without a place it runs on
    in the walk's direction, for so long. Distances are seconds of running. From
    [dev/sv/lay_while_walking.py]. *)

type route = {
  from : Sv_nav.Goal_walk.pose;  (** where the player stands at the start *)
  places : Sv_rules.Goal_route.point list;  (** to run through, in order *)
  ground : Sv_nav.Ground_room.ground;  (** the known rocks and drops *)
  unplaced_ms : float;
      (** the longest to run on with no place believed: then it gives up *)
}
(** The walk, on the plane of the map its places are read in. *)

val opening : route -> Sv_rules.Walk_args.stick_move list
(** The sticks to set off with, from a stand: the first pictures are not read
    before the walk is on its way. *)

type t
(** One walk along the route, and what is known of it while it is run. *)

val make : route -> t
(** The walk begins with the first sticks sent. *)

val place_read : t -> Sv_nav.Place_belief.picture -> unit
(** A picture showed the player here. Only the newest since the last way was
    begun is used. A picture that shows no place is not told. *)

val player : t -> t_ms:float -> Sv_nav.Goal_walk.pose
(** Where the walk has the player at this time, its first place before it runs.
*)

val course : t -> t_ms:float -> float option
(** The heading the walk runs in from there; [None] before it runs. *)

val source : t -> Way_source.t
(** The way laid from the last place believed, once the one before it runs. At
    the last place it runs straight on for a moment, as the scene that ends the
    walk may be a little further; then it gives up. After a flee the way goes
    from where one usually sets the player down, until a place is read. *)
