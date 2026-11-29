(** The game actions that carry the player to another map, moved unchanged out
    of {!Checkpoint_game}: ["fly"] ({!Fly}, landing on the town's landing tile),
    ["lift_floor"] ({!Lift_ride}, below the floor's lift door) and ["ferry"]
    ({!Seagallop}, above the island harbor's sailor). *)

val fly : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Flies with the plan's slot, else the first member that knows Fly, read;
    fails as [bad_args] (repeats) on bad arguments. *)

val lift : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Rides the lift to the argument's floor. *)

val ferry : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Sails the Seagallop from the reckoned map. *)
