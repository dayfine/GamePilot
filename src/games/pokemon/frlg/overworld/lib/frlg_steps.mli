(** FireRed's step model, on foot and surfing: what pressing a direction once
    does, over the maps joined by their warps and edges
    ({!Grid_maps.Connected_maps}). Ported from the fork's
    Overworld/PokemonFRLG_OverworldRoute and PokemonFRLG_OverworldTileRules, for
    the leg planner. Where we differ: the fork has no water, holes or ice;
    surfing ({!Surf_tiles}), holes and ice ({!Ice_floor}) are GamePilot's own,
    from pokefirered. Not modelled yet, so never planned through: spin floors,
    elevation on foot, story gates. *)

open Grid_maps
open Grid_geometry

type costs = {
  grass : int;  (** On top of a tile, for a step into tall grass. *)
  warp : int;  (** A warp's fade. *)
  wander : int;  (** A tile someone may wander onto. *)
  trainer_line : int;
      (** A tile in the line of a trainer who stands and looks one way: a battle
          the walk would rather not start, if they are not beaten yet (same
          weight as the fork). *)
  thin_ice : int;
      (** A step onto thin ice, which a second step drops through
          ({!Ice_floor}): crossed only where the walk has no other way. *)
}

val default_costs : costs
(** Grass 3, warp 10, wander 8, trainer line 100, thin ice 50. *)

type world = {
  maps : Connected_maps.t;
  hidden : Map_features.map_object -> bool;
      (** Whether the object is off the tile the map puts it on, so not in the
          way there: hidden by the story (its [hide_flag] holds), or a trainer
          who walked up to the player ({!Trainer_sight.away_from_home}). *)
  costs : costs;
  edge_stalls : bool;
      (** Whether the game holds the player up a tile on each step onto a
          connected map while it loads the map: true on the Switch, false on
          mGBA. *)
  rock_stairs : Rock_stairs.t;
      (** The tiles a step north off or south onto is slow ({!slow_step}). *)
  cut : Gate_state.t;
      (** The cut trees cut since the last map change ({!with_tree_cut}): their
          gates are open and their trees gone. *)
  walked_up : Connected_maps.place list;
      (** Tiles a trainer who saw the player may have walked up to
          ({!with_walked_up}): nobody steps onto them, and they hold no one,
          since the trainer may stand elsewhere. *)
  boulders : Moved_boulders.t;
      (** The Strength boulders pushed ({!with_boulder_pushed}). *)
  landings : Warp_steps.landings;
      (** Where the holes land: no warp there ({!Warp_steps}). *)
  avoid_holes : bool;
      (** Whether a walk keeps off the holes, so it never drops a floor by
          accident: [true] unless a plan's route opts in ({!with_avoid_holes}).
      *)
}

val world :
  ?hidden:(Map_features.map_object -> bool) ->
  ?edge_stalls:bool ->
  ?rock_stairs:Rock_stairs.t ->
  Connected_maps.t ->
  world
(** Every object shown, {!default_costs}, edges that stall (the console), no
    rock stairs unless given, no tree cut, no trainer walked up, holes avoided.
*)

val with_avoid_holes : world -> avoid_holes:bool -> world
(** The world for a plan's route, by its [avoid_holes]: [false] for a walk that
    may drop through a hole. *)

val with_walked_up : world -> Connected_maps.place list -> world
(** The world with a trainer who walked up to the player on one of the places:
    they stay there after the battle, as the fork's
    Overworld/PokemonFRLG_OverworldReanchor walls their tile in. *)

val with_tree_cut : world -> Connected_maps.place -> world option
(** The world with the cut tree on that tile cut (ported from
    AutoStory/PokemonFRLG_AutoStoryBoulders). [None] when no cut tree's gate has
    the tile. *)

val trees_regrown : world -> world
(** Every cut tree back: a cut tree's flag is temporary, so leaving its map
    regrows it. *)

val with_boulder_pushed :
  world -> Connected_maps.place -> Direction.t -> int -> world
(** The world with the boulder next to the place that way pushed that many tiles
    ({!Moved_boulders.pushed}): planned round where it stands now, or gone if it
    fell through a hole. *)

val boulders_back : world -> world
(** After the player left a map: its boulders back on their map tiles, except
    those on a floor switch or fallen ({!Moved_boulders.back}). *)

val press :
  world ->
  Connected_maps.place ->
  Direction.t ->
  Connected_maps.place Grid_planning.Leg.step option
(** What pressing the direction once does from the place, or [None] if the
    player can't go that way. *)

val on_water : world -> Connected_maps.place -> bool
(** Whether the place is a water tile: a player standing there is surfing. *)

val on_wild : world -> Connected_maps.place -> bool
(** Whether the place is tall grass or water: turning in place there can start a
    wild battle (pokefirered's [TryStartWildEncounter]). *)

val held_at : world -> Connected_maps.place -> Direction.t -> bool
(** Whether holding the direction keeps the player on the place: a wall, but not
    a sign read going north or south, a ledge, a trainer, someone who may walk
    off or be gone ({!Come_and_go_people}), a Strength boulder (it moves), an
    edge onto another map, or a warp to a map not loaded. *)

val sign_ahead : world -> Connected_maps.place -> Direction.t -> bool
(** Whether pressing the direction from the place reads a sign: one on the next
    tile, faced going north or south. *)

val walked_out_onto : world -> Connected_maps.place -> bool
(** Whether a warp that leaves the player on the place came out of a doorway
    above it, which the game walks the player out of before it takes input. *)

val slow_step :
  world -> Connected_maps.place -> Direction.t -> Connected_maps.place -> bool
(** [slow_step w place d next]: whether the step from [place] to [next] going
    [d] is slow: north off a rock stair or south onto one (pokefirered's
    [PlayerIsMovingOnRockStairs]). *)

val hop_tiles : world -> Connected_maps.place -> Direction.t -> int
(** Tiles one press moves the player: 2 over a ledge, else 1. *)

val slide_tiles : world -> Connected_maps.place -> Direction.t -> int option
(** The tiles a press onto ice moves the player, its slide included
    ({!Ice_floor}); [None] for a press onto no ice. *)

val model : world -> Connected_maps.place Grid_planning.Step_model.t

val may_wander_onto : world -> Connected_maps.place -> bool
(** Someone shown may wander onto the tile (it is in a wander box). *)
