(** BDSP's step model on foot: what pressing a direction once does, over the
    maps joined where they meet ({!Bdsp_world}), for the shared leg planner.
    Ported from the fork's AutoStory/Data/PokemonBDSP_AutoStoryWorld.cpp (the
    walk rules: which tiles the player stands on, what a step does, where a wall
    holds the player) and the step and leg costs of
    PokemonBDSP_AutoStoryRoutePlanner.cpp. A door is never walked through here,
    as in the fork: a plan steps into it. Not modelled yet: trainers' sight, the
    scenes' triggers, water. *)

open Grid_maps
open Grid_geometry

type costs = {
  grass : int;  (** On top of a tile, for a step into tall grass. *)
  wander : int;  (** A tile someone may wander onto. *)
}
(** What a step costs the planner on top of its tile. *)

val default_costs : costs
(** The fork's step costs (PokemonBDSP_AutoStoryRoutePlanner.cpp): grass 4,
    wander 3. *)

val leg_costs : Grid_planning.Leg_costs.t
(** The fork's leg costs (the same file) for the leg planner: a tile 1, a turn
    (a new leg) 8, an open stop 50. *)

type world = { maps : Connected_maps.t; costs : costs }
(** The maps walked on, and the costs the planner weighs on them. *)

val world : Connected_maps.t -> world
(** The maps, with {!default_costs}. *)

val standable : world -> Connected_maps.place -> bool
(** Open ground or tall grass, with nobody standing still on it: a person who
    wanders does not hold a tile (the walker waits for them). *)

val press :
  world ->
  Connected_maps.place ->
  Direction.t ->
  Connected_maps.place Grid_planning.Leg.step option
(** What pressing the direction once does: onto the next tile, on this map or
    across its edge, if {!standable}; over a ledge walked into its way, to the
    tile past it; else [None]. *)

val held_at : world -> Connected_maps.place -> Direction.t -> bool
(** Whether holding the direction keeps the player here, a wall to stop against:
    not a door (walked into, it enters), not a person (they may talk or walk
    off), not ground off the maps (it may be an exit). *)

val model : world -> Connected_maps.place Grid_planning.Step_model.t
(** {!press} and {!held_at} for the leg planner, weighing no risks of its own.
*)
