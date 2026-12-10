(** The ["waterfall"] game action: on Surf below falls, facing north, up the
    falls to the first tile above them (pret pokefirered EventScript_Waterfall,
    Task_UseWaterfall). The maps draw falls as water, so the plan declares the
    tile above them. GamePilot's own: no fork branch has a Waterfall step;
    modelled on {!Surf}. *)

type game_steps = {
  turn : Grid_geometry.Direction.t -> unit;
      (** A tap that turns the player to face that way without a step. *)
  climb : unit -> (unit, Pokemon_engine.Failure.cause) result;
      (** A on the falls, YES, and the climb waited out to a quiet overworld. *)
}
(** What climbing the falls does in the game. *)

val climb_falls :
  game_steps ->
  facing:Grid_geometry.Direction.t option ->
  (unit, Pokemon_engine.Failure.cause) result
(** A turn north when the player faces another way (or the way is not known),
    then the climb. *)

val climb_on_screen :
  log:(string -> unit) -> unit -> (unit, Pokemon_engine.Failure.cause) result
(** The climb on the console, as {!Surf.surf} starts Surf: A, YES, then the
    settle back to the overworld through the climb. Fails as
    [waterfall_no_prompt] when no Yes/No box comes. *)

val checkpoint_game_steps : Checkpoint_state.t -> game_steps
(** The steps on the console. *)

val run : Checkpoint_state.t -> Pokemon_engine.Game.game_action
(** The action from the reckoned facing; it reads no args. Fails as [bad_args]
    (repeats) when the event declares no pose after it (the tile above the
    falls). *)
