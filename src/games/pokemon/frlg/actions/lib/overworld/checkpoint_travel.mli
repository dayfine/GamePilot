(** The game actions that carry the player to another map: ["fly"] ({!Fly},
    landing on the town's landing tile), ["lift_floor"] ({!Lift_ride}, below the
    floor's lift door) and ["ferry"] ({!Seagallop}, above the island harbor's
    sailor). *)

val fly : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Flies with the member in the plan's slot, else in the run's
    [--options fly_slot=N] ({!Fly_args.slot}), its menu checked for FLY
    ({!Fly.fly_row}); fails as [bad_args] (repeats) on bad arguments. *)

val lift : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Rides the lift to the argument's floor. *)

val ferry : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** Sails the Seagallop from the reckoned map. *)
