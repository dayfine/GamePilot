(** Cut trees in the reckoned world: a ["cut_tree"] that passed opens its tree
    for the planner and puts the player on it ({!Tree_cut.cut}, the fork's
    tree_cut), and the trees grow back once the player leaves the map
    ({!Tree_cut.regrown}), as the game puts its Strength boulders back
    ({!Frlg_overworld.Frlg_steps.boulders_back}). *)

val regrowing : Checkpoint_state.t -> (unit -> 'a) -> 'a
(** Runs an event's handler, the trees regrown and the boulders put back when it
    left the map. *)

val cutting :
  Checkpoint_state.t ->
  string * Pokemon_engine.Game.game_action ->
  string * Pokemon_engine.Game.game_action
(** The named game action, ["cut_tree"]'s cutting the tree in the reckoned world
    after it passed; a ["cut_tree"] that passed with no readable ["direction"]
    fails as [bad_args] (repeats). *)
