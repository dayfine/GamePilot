(** Plans a BDSP plan's walks with {!Bdsp_steps} on the shared
    {!Grid_pose_routes}, as the fork's AutoStory/Data/
    PokemonBDSP_AutoStoryRoutePlanner.cpp does: a [route] event's walk to its
    target pose, the cheapest by BDSP's costs, and a [legs] event's legs as
    written, pressed tile by tile. Pure. *)

open Grid_maps
open Grid_geometry
module Pose = Pokemon_engine.Pose

val place_of :
  Bdsp_steps.world -> Pose.observed -> (Connected_maps.place, string) result
(** The observed pose's place, or why there is none (its map is not loaded). *)

val observed_of :
  Bdsp_steps.world ->
  Connected_maps.place ->
  Direction.t option ->
  Pose.observed
(** The place as a pose: its map's name and tile, facing that way if known. *)

val at_target : Bdsp_steps.world -> Pose.grid -> Connected_maps.place -> bool
(** On the target's map, on one of its tiles (any, when it lists none). *)

val plan :
  Bdsp_steps.world ->
  from:Connected_maps.place ->
  facing:Direction.t option ->
  Pose.grid ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** The cheapest legs to the target ({!Bdsp_steps.leg_costs}), ending facing its
    way when it names one; an error names the target when its map is not loaded
    or no walk reaches it. *)

val plan_legs :
  Bdsp_steps.world ->
  from:Connected_maps.place ->
  Pokemon_engine.Pokemon_action.leg list ->
  (Connected_maps.place Grid_planning.Leg.t list, string) result
(** Each plan leg pressed tile by tile from [from], its steps joined into walk
    legs on their own. An error names the first press that goes nowhere, or a
    leg of fewer than one tile. *)
