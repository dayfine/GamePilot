(** A plan's [route] event planned on any grid game: the walk from where the
    player stands to a plan's target pose (a map, the tiles that will do, the
    way to face), with the game's step model and the shared leg planner. Pure.
*)

open Grid_maps
open Grid_geometry

val place_of :
  Connected_maps.t ->
  Pokemon_engine.Pose.observed ->
  (Connected_maps.place, string) result
(** The observed pose's place, or why there is none (its map is not loaded). *)

val observed_of :
  Connected_maps.t ->
  Connected_maps.place ->
  Direction.t option ->
  Pokemon_engine.Pose.observed
(** The place as a pose: its map's name and tile, facing that way if known. *)

val at_target :
  Connected_maps.t -> Pokemon_engine.Pose.grid -> Connected_maps.place -> bool
(** On the target's map, on one of its tiles (any, when it lists none). *)

val plan :
  ?costs:Grid_planning.Leg_costs.t ->
  Connected_maps.t ->
  Connected_maps.place Grid_planning.Step_model.t ->
  from:Connected_maps.place ->
  facing:Direction.t option ->
  Pokemon_engine.Pose.grid ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** The cheapest legs to the target by the model (at [costs], else the
    planner's), ending facing its way when it names one; an error names the
    target when its map is not loaded or no walk reaches it. *)
