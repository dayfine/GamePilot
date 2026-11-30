(** The ["surf_off"] game action: from the water, one step onto the land the
    given way. A wild RNG Surf catch ({!Surf}, then the catch) leaves the player
    on the water tile its shore faces, which the walk planner can't start from;
    this steps back onto the shore so the walk back plans from there. Unlike
    {!Surf_legs}, it moves exactly one tile: holding on would walk the player
    on, e.g. into Vermilion's Pokémon Center door (19-switch-tentacool,
    2026-11-30: the walk back, planned from the shore, started on the water and
    stopped one tile short of the door).

    GamePilot's own: the fork has no Surf catch, so there is no C++ to lay
    beside it. *)

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
      (** A tap that turns the player to face that way without a step. *)
  step : Grid_geometry.Direction.t -> unit;
      (** One tile's hold that way, then the wait for the step off the water. *)
}
(** What stepping off does in the game. *)

val direction_of_args :
  Json_field.obj ->
  (Grid_geometry.Direction.t, Pokemon_engine.Failure.cause) result
(** The args' ["direction"]; [bad_args] naming the field otherwise. *)

val step_off :
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  Grid_geometry.Direction.t ->
  unit
(** A turn when the player faces another way (or the way is not known), the
    step, then a turn back to face the water, as the shore's place faces it: the
    walk on plans from that pose. *)

val step_off_wait_ms : int
(** After the step's hold: 1000, for the hop off the water to land. *)

val checkpoint_game_steps : Checkpoint_state.t -> game_steps
(** The steps on the console. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action from the reckoned facing. Fails as [bad_args] (repeats) when the
    args are bad or the event declares no pose after it (the shore). *)
