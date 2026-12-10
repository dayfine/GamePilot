(** Plans a story [route] event's walk: from where the player stands to a plan's
    target pose (a map, the tiles that will do, the way to face), with
    {!Frlg_steps} and the shared leg planner. Pure. *)

open Grid_maps
open Grid_geometry

val place_of :
  Frlg_steps.world ->
  Pokemon_engine.Pose.observed ->
  (Connected_maps.place, string) result
(** The observed pose's place, or why there is none (its map is not loaded). *)

val observed_of :
  Frlg_steps.world ->
  Connected_maps.place ->
  Direction.t option ->
  Pokemon_engine.Pose.observed

val at_target :
  Frlg_steps.world -> Pokemon_engine.Pose.grid -> Connected_maps.place -> bool
(** On the target's map, on one of its tiles (any, when it lists none). *)

val plan :
  Frlg_steps.world ->
  from:Connected_maps.place ->
  facing:Direction.t option ->
  Pokemon_engine.Pose.grid ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** The cheapest legs to the target, ending facing its way when it names one; an
    error names the target when its map is not loaded or no walk reaches it. *)

val is_outdoors : Frlg_steps.world -> string -> bool
(** Whether the named map is loaded and outdoors where Fly works. *)

val pose_matches :
  Frlg_steps.world ->
  Pokemon_engine.Pose.t ->
  Pokemon_engine.Pose.observed ->
  bool
(** Whether the player at [observed] is where a declared pose says: any outdoor
    map for [Anywhere Outdoors], else {!Pokemon_engine.Pose.matches}. *)

val plan_outdoors :
  Frlg_steps.world ->
  from:Connected_maps.place ->
  facing:Direction.t option ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** The cheapest legs from [from] to any outdoor map where Fly works. *)
