(** A source of ways ({!Way_source}) for a walk along places on a map: it reads
    where pictures show the player, has the walk's estimate go on from those it
    believes ({!Sv_place.Walk_estimate}), and answers with the path through the
    places left, round the known rocks. Without a place it runs on in the walk's
    direction, until it gives up after the route's [unplaced_ms]. GamePilot's
    own. *)

type t
(** A route, and how to read where on it the player is. *)

val make :
  Sv_rules.Goal_route.t ->
  read:(Effects.measurements -> Sv_place.Place_belief.picture option) ->
  read_in_battle:(unit -> Sv_motion.Goal_walk.pose option) ->
  t
(** [read] gives the newest picture that shows the player, by what is measured
    now. Each is used once, and of those that come while a way waits to begin
    only the newest. [read_in_battle] gives where a battle's camera shows the
    player, asked once as it begins; it may wait for a picture. *)

val opening : t -> Sv_motion.Motion.t -> Sv_ways.Planned_path.t
(** The path to set off on, from a stand where the route begins, for a walk that
    travels so: through the first places, for 3 s at most. Where no way leads to
    the last place, on in the direction of the first ({!Sv_ways.Run_on.path}),
    and where that is not free or too far aside of the camera, straight ahead.
*)

val source : t -> camera:Way_source.camera -> Way_source.t
(** A way is laid once the one before it runs, or cannot begin where it was to:
    from the last place believed, a flee's landing, or the count alone. The
    estimate it is given must begin where the route does. At the last place it
    runs on ({!Past_the_end}), then is [At_the_end]. *)
